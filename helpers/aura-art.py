#!/usr/bin/env python3
"""AURA artwork helper: cache, pixelate and extract a colour palette.

Usage:
    aura-art.py --url <mpris art url or file path> --cache <dir> --pixels 56

Prints one JSON object on stdout:
    {"ok": true, "pix": "/path/pix_xxx_56.png", "colors": ["#rrggbb", ...],
     "palette": {"bg1": ..., "bg2": ..., "accent": ..., "accent2": ...,
                 "text": ..., "muted": ..., "glow": ...}}

Only the Python standard library and ffmpeg/curl are used. On failure it
prints {"ok": false, "error": "..."} and exits 0 so callers can show a fallback.
"""

import argparse
import colorsys
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import urllib.parse

OUT_SIZE = 256  # pixelated PNG is generated at this square size


def hexc(r, g, b):
    return "#%02x%02x%02x" % (max(0, min(255, int(round(r)))),
                              max(0, min(255, int(round(g)))),
                              max(0, min(255, int(round(b)))))


def mix(c1, c2, t):
    return tuple(c1[i] * (1.0 - t) + c2[i] * t for i in range(3))


def rgb_to_hsv(c):
    h, s, v = colorsys.rgb_to_hsv(c[0] / 255.0, c[1] / 255.0, c[2] / 255.0)
    return h * 360.0, s, v


def hsv_to_rgb(h, s, v):
    r, g, b = colorsys.hsv_to_rgb((h % 360.0) / 360.0, max(0.0, min(1.0, s)), max(0.0, min(1.0, v)))
    return (r * 255.0, g * 255.0, b * 255.0)


def hue_dist(a, b):
    d = abs(a - b) % 360.0
    return min(d, 360.0 - d)


def make_palette(pixels):
    """Build a dark-mode-first palette from a small list of RGB pixels."""
    if not pixels:
        return None
    hsv = [rgb_to_hsv(p) for p in pixels]
    # most vibrant pixel = accent seed
    def vib(i):
        h, s, v = hsv[i]
        return s * 1.0 + v * 0.45

    accent_i = max(range(len(pixels)), key=vib)
    ah, as_, av = hsv[accent_i]

    # second accent: different hue that is still colourful
    best2, best2_score = None, -1.0
    for i in range(len(pixels)):
        h, s, v = hsv[i]
        if hue_dist(h, ah) > 35.0 and s > 0.12:
            score = vib(i) + (hue_dist(h, ah) / 360.0) * 0.4
            if score > best2_score:
                best2, best2_score = i, score
    if best2 is not None:
        a2h, a2s, a2v = hsv[best2]
    else:
        a2h, a2s, a2v = ah + 150.0, max(0.55, as_), max(0.75, av)

    # dominant hue: average hue of saturated pixels
    sat_px = [hsv[i] for i in range(len(pixels)) if hsv[i][1] > 0.12]
    if sat_px:
        # circular mean hue
        sx = sum(h[1] * (h[2] ** 0.5) * math.cos(math.radians(h[0])) for h in sat_px)
        sy = sum(h[1] * (h[2] ** 0.5) * math.sin(math.radians(h[0])) for h in sat_px)
        dom_h = math.degrees(math.atan2(sy, sx)) % 360.0
    else:
        dom_h = ah

    grey = max(s for _, s, _ in hsv) < 0.10
    if grey:
        lums = sorted(hsv, key=lambda t: t[2])
        av = lums[-1][2]
        ah, as_, av = dom_h, 0.12, max(0.86, av)

    accent = hsv_to_rgb(ah, max(0.62, as_), max(0.88, av))
    accent2 = hsv_to_rgb(a2h, max(0.60, a2s), max(0.82, a2v))

    bg1 = hsv_to_rgb(dom_h, 0.55 if not grey else 0.10, 0.055)
    bg2 = hsv_to_rgb(a2h if best2 is not None else dom_h + 28.0, 0.58 if not grey else 0.12, 0.20)
    text = hsv_to_rgb(dom_h, 0.07, 0.97)
    muted = mix(hsv_to_rgb(dom_h, 0.28, 0.70), hsv_to_rgb(dom_h, 0.2, 0.4), 0.25)
    glow = mix(accent, (255, 255, 255), 0.25)

    # six representative swatches (vibrant ones first)
    order = sorted(range(len(pixels)), key=vib, reverse=True)[:6]
    colors = [hexc(*pixels[i]) for i in order]
    return {
        "bg1": hexc(*bg1), "bg2": hexc(*bg2),
        "accent": hexc(*accent), "accent2": hexc(*accent2),
        "text": hexc(*text), "muted": hexc(*muted), "glow": hexc(*glow),
        "colors": colors,
    }


def run(cmd, timeout=30, **kw):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout, **kw)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--cache", required=True)
    ap.add_argument("--pixels", type=int, default=56)
    args = ap.parse_args()

    pixels_n = max(8, min(160, args.pixels))
    os.makedirs(args.cache, exist_ok=True)
    url = args.url.strip()
    if not url:
        print(json.dumps({"ok": False, "error": "no artwork url"}))
        return 0

    def fail(msg):
        print(json.dumps({"ok": False, "error": msg}))
        return 0

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return fail("ffmpeg not found")

    digest = hashlib.sha1(url.encode("utf-8")).hexdigest()[:16]
    src = None
    if url.startswith("file://"):
        src = urllib.parse.unquote(urllib.parse.urlparse(url).path)
        if not os.path.isfile(src):
            return fail("artwork file not found: " + src)
    elif url.startswith("http://") or url.startswith("https://"):
        cached = os.path.join(args.cache, "src_" + digest)
        if not (os.path.isfile(cached) and os.path.getsize(cached) > 64):
            curl = shutil.which("curl")
            if not curl:
                return fail("curl not found")
            tmp = cached + ".part"
            try:
                r = run([curl, "-fsSL", "--max-time", "20", "-A", "AURA/1.0 (music player)",
                         "-o", tmp, url], timeout=30)
                if r.returncode != 0 or not os.path.isfile(tmp) or os.path.getsize(tmp) <= 64:
                    try:
                        os.unlink(tmp)
                    except OSError:
                        pass
                    return fail("download failed")
                os.replace(tmp, cached)
            except Exception as e:
                return fail("download error: %s" % e)
        src = cached
    else:
        # plain path
        if os.path.isfile(url):
            src = url
        else:
            return fail("unsupported artwork url")

    pix = os.path.join(args.cache, "pix_%s_%d.png" % (digest, pixels_n))
    if not os.path.isfile(pix):
        tmp = pix + ".part.png"
        vf = ("scale=%d:%d:force_original_aspect_ratio=increase:flags=area,"
              "crop=%d:%d,scale=%d:%d:flags=neighbor" % (pixels_n, pixels_n, pixels_n, pixels_n,
                                                          OUT_SIZE, OUT_SIZE))
        try:
            r = run([ffmpeg, "-y", "-v", "error", "-i", src, "-vf", vf, "-frames:v", "1",
                     "-an", "-update", "1", tmp], timeout=40)
        except Exception as e:
            return fail("ffmpeg error: %s" % e)
        if r.returncode != 0 or not os.path.isfile(tmp):
            try:
                os.unlink(tmp)
            except OSError:
                pass
            return fail("cannot decode artwork")
        os.replace(tmp, pix)

    # colour palette from a 6x6 area-averaged sample of the artwork
    sample_file = os.path.join(args.cache, "src_%s_6x6" % digest)
    try:
        if not os.path.isfile(sample_file):
            r = run([ffmpeg, "-y", "-v", "error", "-i", src, "-vf", "scale=6:6:flags=area",
                     "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], timeout=30)
            if r.returncode != 0 or len(r.stdout) < 108:
                return fail("cannot sample artwork")
            with open(sample_file + ".part", "wb") as f:
                f.write(r.stdout[:108])
            os.replace(sample_file + ".part", sample_file)
        with open(sample_file, "rb") as f:
            raw = f.read(108)
    except Exception as e:
        return fail("palette error: %s" % e)
    px = [(raw[i], raw[i + 1], raw[i + 2]) for i in range(0, 108, 3)]
    pal = make_palette(px)
    print(json.dumps({"ok": True, "pix": pix, "colors": pal["colors"], "palette": pal,
                      "pixels": pixels_n}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
