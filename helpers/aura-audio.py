#!/usr/bin/env python3
"""AURA audio analysis helper.

Captures the default PipeWire/Pulse sink monitor with `parec`, runs an
independent FFT (no CAVA), and pushes one JSON line per audio frame to every
client connected on a Unix stream socket:

    {"b": [48 band values 0..1], "w": [48 waveform samples -1..1],
     "v": 0.42, "l": 0.18}

`v` is the overall loudness, `l` is the bass (low band) energy.
Clients may send JSON lines back to tune the analysis live:
    {"sensitivity": 1.2, "smoothing": 0.6, "tilt": 0.8}

Only the Python standard library is used.
"""

import argparse
import json
import math
import os
import selectors
import signal
import socket
import subprocess
import sys
import threading
import time

RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "aura")
DEFAULT_SOCKET = os.path.join(RUNTIME, "spectrum.sock")


def fft(re, im):
    """In-place radix-2 FFT on two float lists of power-of-two length."""
    n = len(re)
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j |= bit
        if i < j:
            re[i], re[j] = re[j], re[i]
            im[i], im[j] = im[j], im[i]
    length = 2
    while length <= n:
        ang = -2.0 * math.pi / length
        wr = math.cos(ang)
        wi = math.sin(ang)
        half = length >> 1
        for i in range(0, n, length):
            cr, ci = 1.0, 0.0
            end = i + half
            for k in range(i, end):
                ur, ui = re[k], im[k]
                vr = re[k + half] * cr - im[k + half] * ci
                vi = re[k + half] * ci + im[k + half] * cr
                re[k], im[k] = ur + vr, ui + vi
                re[k + half], im[k + half] = ur - vr, ui - vi
                cr, ci = cr * wr - ci * wi, cr * wi + ci * wr
        length <<= 1


class Analyzer:
    def __init__(self, rate, frame, bands, wave_points, sensitivity, smoothing, tilt):
        self.rate = rate
        self.frame = frame
        self.bands = bands
        self.wave_points = wave_points
        self.sensitivity = sensitivity
        self.smoothing = smoothing
        self.tilt = tilt
        self.hann = [0.5 - 0.5 * math.cos(2.0 * math.pi * i / (frame - 1)) for i in range(frame)]
        self.prev = [0.0] * bands
        self.bass = 0.0
        self.level = 0.0
        self.bin_hz = rate / float(frame)
        # log-spaced band -> FFT bin ranges
        fmin, fmax = 40.0, min(11000.0, rate / 2.0 - 1.0)
        self.ranges = []
        for i in range(bands):
            f0 = fmin * (fmax / fmin) ** (i / float(bands))
            f1 = fmin * (fmax / fmin) ** ((i + 1) / float(bands))
            k0 = max(1, int(f0 / self.bin_hz))
            k1 = max(k0 + 1, int(f1 / self.bin_hz))
            k1 = min(k1, frame // 2)
            if k0 >= frame // 2:
                k0 = frame // 2 - 1
            self.ranges.append((k0, k1))
        self.chunk = max(1, frame // wave_points)

    def process(self, samples):
        """samples: list of float in -1..1 with length == frame."""
        n = self.frame
        re = [samples[i] * self.hann[i] for i in range(n)]
        im = [0.0] * n
        fft(re, im)

        sens_db = 20.0 * math.log10(max(0.05, self.sensitivity))
        tilt = self.tilt
        nb = self.bands
        prev = self.prev
        s = max(0.0, min(0.98, self.smoothing))
        k_up = 0.70
        k_down = 0.10 + (1.0 - s) * 0.45
        out_b = []
        norm = 2.0 / (n * 0.5)
        for i in range(nb):
            k0, k1 = self.ranges[i]
            mag = 0.0
            for k in range(k0, k1):
                m = math.hypot(re[k], im[k])
                if m > mag:
                    mag = m
            amp = mag * norm
            db = 20.0 * math.log10(amp + 1e-9) + sens_db + tilt * 7.0 * (i / float(nb - 1))
            v = (db + 60.0) / 60.0
            v = 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)
            p = prev[i]
            p += (v - p) * (k_up if v > p else k_down)
            prev[i] = p
            out_b.append(round(p, 2))

        # waveform: peak of each chunk keeps transients visible
        wave = []
        ch = self.chunk
        for c in range(self.wave_points):
            seg = samples[c * ch:(c + 1) * ch]
            if not seg:
                wave.append(0.0)
                continue
            peak = max(seg, key=abs)
            wave.append(round(max(-1.0, min(1.0, peak * 1.4)), 2))

        # loudness and bass
        rms = math.sqrt(sum(x * x for x in samples) / float(n))
        db_rms = 20.0 * math.log10(rms * max(0.05, self.sensitivity) + 1e-6)
        lvl = max(0.0, min(1.0, (db_rms + 50.0) / 50.0))
        self.level += (lvl - self.level) * (0.5 if lvl > self.level else 0.15)
        bass_now = sum(out_b[: max(1, nb // 8)]) / max(1, nb // 8)
        self.bass += (bass_now - self.bass) * (0.6 if bass_now > self.bass else 0.18)
        return {
            "b": out_b,
            "w": wave,
            "v": round(self.level, 2),
            "l": round(self.bass, 2),
        }


class AudioThread(threading.Thread):
    """Reads raw F32LE mono frames from parec, computes spectrum, stores latest."""

    def __init__(self, args, analyzer, stop):
        super().__init__(daemon=True)
        self.args = args
        self.analyzer = analyzer
        self.stop = stop
        self.latest = None
        self.lock = threading.Lock()
        self.want = False        # main thread sets: at least one client connected
        self.proc = None
        self.ok = False          # capture stream alive

    def _spawn(self):
        cmd = [
            "parec",
            "--client-name=aura-audio",
            "--stream-name=AURA analysis",
            "--device=" + self.args.device,
            "--format=float32le",
            "--rate=%d" % self.args.rate,
            "--channels=1",
            "--raw",
        ]
        self.proc = subprocess.Popen(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0
        )
        self.ok = True

    def run(self):
        frame_bytes = self.analyzer.frame * 4
        while not self.stop.is_set():
            if self.proc is None:
                try:
                    self._spawn()
                except Exception as e:  # parec missing or failed
                    print("aura-audio: cannot start parec: %s" % e, file=sys.stderr, flush=True)
                    self.ok = False
                    time.sleep(2.0)
                    continue
                print("aura-audio: capturing %s @ %d Hz" % (self.args.device, self.args.rate),
                      file=sys.stderr, flush=True)
            try:
                buf = bytearray()
                while len(buf) < frame_bytes and not self.stop.is_set():
                    chunk = self.proc.stdout.read(frame_bytes - len(buf))
                    if not chunk:
                        break
                    buf.extend(chunk)
                if len(buf) < frame_bytes:
                    raise EOFError("parec closed")
            except Exception:
                self.ok = False
                self.proc.poll()
                self.proc = None
                time.sleep(1.0)
                continue
            if not self.want:
                continue
            try:
                import struct
                samples = list(struct.unpack("<%df" % self.analyzer.frame, bytes(buf)))
                result = self.analyzer.process(samples)
                line = json.dumps(result, separators=(",", ":")) + "\n"
                with self.lock:
                    self.latest = line
            except Exception as e:
                print("aura-audio: analysis error: %s" % e, file=sys.stderr, flush=True)


def main():
    ap = argparse.ArgumentParser(description="AURA audio analysis helper")
    ap.add_argument("--socket", default=DEFAULT_SOCKET)
    ap.add_argument("--device", default="@DEFAULT_MONITOR@")
    ap.add_argument("--rate", type=int, default=24000)
    ap.add_argument("--frame", type=int, default=1024)
    ap.add_argument("--bands", type=int, default=48)
    ap.add_argument("--wave", type=int, default=48)
    ap.add_argument("--sensitivity", type=float, default=1.0)
    ap.add_argument("--smoothing", type=float, default=0.6)
    ap.add_argument("--tilt", type=float, default=0.8)
    args = ap.parse_args()

    if args.frame & (args.frame - 1):
        print("aura-audio: --frame must be a power of two", file=sys.stderr)
        return 2

    analyzer = Analyzer(args.rate, args.frame, args.bands, args.wave,
                        args.sensitivity, args.smoothing, args.tilt)
    stop = threading.Event()
    worker = AudioThread(args, analyzer, stop)

    sock_path = args.socket
    try:
        os.makedirs(os.path.dirname(sock_path), exist_ok=True)
    except Exception:
        pass
    try:
        os.unlink(sock_path)
    except FileNotFoundError:
        pass

    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(sock_path)
    server.listen(8)
    server.setblocking(False)
    try:
        os.chmod(sock_path, 0o600)
    except Exception:
        pass

    sel = selectors.DefaultSelector()
    sel.register(server, selectors.EVENT_READ, "server")
    clients = {}  # sock -> bytearray buffer

    def on_signal(_signum, _frame):
        stop.set()

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    worker.start()
    print("aura-audio: socket %s" % sock_path, file=sys.stderr, flush=True)

    try:
        while not stop.is_set():
            events = sel.select(timeout=0.004)
            for key, _mask in events:
                if key.data == "server":
                    try:
                        conn, _ = server.accept()
                        conn.setblocking(False)
                        clients[conn] = bytearray()
                        sel.register(conn, selectors.EVENT_READ, "client")
                        worker.want = True
                    except OSError:
                        pass
                else:
                    conn = key.fileobj
                    try:
                        data = conn.recv(4096)
                    except OSError:
                        data = b""
                    if not data:
                        sel.unregister(conn)
                        clients.pop(conn, None)
                        conn.close()
                        worker.want = len(clients) > 0
                        continue
                    buf = clients[conn]
                    buf.extend(data)
                    while b"\n" in buf:
                        line, _, rest = buf.partition(b"\n")
                        buf[:] = rest
                        try:
                            cmd = json.loads(line.decode("utf-8", "replace"))
                        except Exception:
                            continue
                        if not isinstance(cmd, dict):
                            continue
                        if "sensitivity" in cmd:
                            try:
                                analyzer.sensitivity = max(0.1, min(5.0, float(cmd["sensitivity"])))
                            except Exception:
                                pass
                        if "smoothing" in cmd:
                            try:
                                analyzer.smoothing = max(0.0, min(0.98, float(cmd["smoothing"])))
                            except Exception:
                                pass
                        if "tilt" in cmd:
                            try:
                                analyzer.tilt = max(0.0, min(2.0, float(cmd["tilt"])))
                            except Exception:
                                pass
            line = None
            with worker.lock:
                if worker.latest is not None:
                    line = worker.latest
                    worker.latest = None
            if line is not None and clients:
                dead = []
                for conn in list(clients.keys()):
                    try:
                        conn.sendall(line.encode("utf-8"))
                    except OSError:
                        dead.append(conn)
                for conn in dead:
                    try:
                        sel.unregister(conn)
                    except Exception:
                        pass
                    clients.pop(conn, None)
                    conn.close()
                    worker.want = len(clients) > 0
    finally:
        stop.set()
        try:
            if worker.proc is not None:
                worker.proc.terminate()
        except Exception:
            pass
        try:
            server.close()
            os.unlink(sock_path)
        except Exception:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
