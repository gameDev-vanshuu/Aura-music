#!/usr/bin/env python3
"""
Project AURA Helper Service
Handles:
  1. Artwork downloading, caching, FFmpeg pixelation, and dominant colour extraction.
  2. Synchronized LRC & unsynced lyrics discovery (local .lrc, embedded tags via ffprobe,
     disk cache, and LRCLIB API fallback) and timestamp parsing.
Zero external Python dependencies (uses stdlib + ffmpeg/ffprobe).
"""

from __future__ import annotations

import argparse
import base64
import colorsys
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any


def default_cache_dir() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return Path(xdg) / "aura"


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{max(0, min(255, r)):02x}{max(0, min(255, g)):02x}{max(0, min(255, b)):02x}"


def ensure_vivid_color(r: int, g: int, b: int, min_sat: float = 0.55, min_val: float = 0.72) -> tuple[int, int, int]:
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    s = max(s, min_sat) if s > 0.08 else 0.75
    v = max(v, min_val)
    nr, ng, nb = colorsys.hsv_to_rgb(h, min(1.0, s), min(1.0, v))
    return int(nr * 255), int(ng * 255), int(nb * 255)


def darken_for_bg(r: int, g: int, b: int, max_val: float = 0.16) -> tuple[int, int, int]:
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    v = min(max_val, max(0.06, v * 0.28))
    s = min(0.85, max(0.25, s))
    nr, ng, nb = colorsys.hsv_to_rgb(h, s, v)
    return int(nr * 255), int(ng * 255), int(nb * 255)


def extract_palette_from_rgb_bytes(raw: bytes) -> dict[str, Any]:
    """Extracts background, primary accent, secondary accent, and top palette from raw RGB24 bytes."""
    if len(raw) < 3:
        return {
            "palette": ["#0b0a16", "#00f0ff", "#ff2a85", "#ffe600"],
            "bg": "#0b0a16",
            "accent": "#00f0ff",
            "secondary": "#ff2a85",
        }

    # Quantize to 5-bit per channel buckets for fast histogram clustering
    buckets: dict[tuple[int, int, int], list[int]] = {}
    total_r = total_g = total_b = count = 0
    for i in range(0, len(raw) - 2, 3):
        r, g, b = raw[i], raw[i + 1], raw[i + 2]
        total_r += r
        total_g += g
        total_b += b
        count += 1
        key = (r >> 4, g >> 4, b >> 4)
        entry = buckets.get(key)
        if entry is None:
            buckets[key] = [1, r, g, b]
        else:
            entry[0] += 1
            entry[1] += r
            entry[2] += g
            entry[3] += b

    avg_r = total_r // max(1, count)
    avg_g = total_g // max(1, count)
    avg_b = total_b // max(1, count)

    candidates: list[tuple[float, tuple[int, int, int]]] = []
    for cnt, sr, sg, sb in buckets.values():
        r, g, b = sr // cnt, sg // cnt, sb // cnt
        _, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        # Prefer saturated, non-black/non-white pixels with meaningful area
        score = (cnt / max(1, count)) * (0.25 + 2.5 * s) * (0.2 + v * (1.15 - 0.5 * v))
        candidates.append((score, (r, g, b)))

    candidates.sort(key=lambda x: x[0], reverse=True)

    distinct: list[tuple[int, int, int]] = []
    for _, rgb in candidates:
        if all(
            math.sqrt((rgb[0] - d[0]) ** 2 + (rgb[1] - d[1]) ** 2 + (rgb[2] - d[2]) ** 2) > 52
            for d in distinct
        ):
            distinct.append(rgb)
        if len(distinct) >= 5:
            break

    while len(distinct) < 3:
        distinct.append((0, 240, 255) if len(distinct) == 0 else (255, 42, 133))

    bg_rgb = darken_for_bg(avg_r, avg_g, avg_b)
    acc_rgb = ensure_vivid_color(*distinct[0])
    sec_rgb = ensure_vivid_color(*distinct[1], min_sat=0.5, min_val=0.68)

    # Ensure secondary differs visibly from primary accent
    if math.sqrt(sum((acc_rgb[i] - sec_rgb[i]) ** 2 for i in range(3))) < 65 and len(distinct) > 2:
        sec_rgb = ensure_vivid_color(*distinct[2], min_sat=0.5, min_val=0.68)

    palette_hex = [rgb_to_hex(*bg_rgb), rgb_to_hex(*acc_rgb), rgb_to_hex(*sec_rgb)]
    for rgb in distinct[:4]:
        hx = rgb_to_hex(*rgb)
        if hx not in palette_hex:
            palette_hex.append(hx)

    return {
        "palette": palette_hex[:6],
        "bg": rgb_to_hex(*bg_rgb),
        "accent": rgb_to_hex(*acc_rgb),
        "secondary": rgb_to_hex(*sec_rgb),
    }


def resolve_source_image(url: str, cache_art_dir: Path) -> Path | None:
    if not url:
        return None
    url = url.strip()

    if url.startswith("file://"):
        parsed = urllib.parse.urlparse(url)
        local_path = Path(urllib.parse.unquote(parsed.path))
        return local_path if local_path.is_file() else None

    if os.path.isabs(url) and os.path.isfile(url):
        return Path(url)

    key = hashlib.sha1(url.encode("utf-8")).hexdigest()
    orig_path = cache_art_dir / f"src_{key}.img"
    if orig_path.is_file() and orig_path.stat().st_size > 0:
        return orig_path

    if url.startswith("data:image/"):
        try:
            header, b64 = url.split(",", 1)
            if ";base64" in header:
                data = base64.b64decode(b64)
            else:
                data = urllib.parse.unquote_to_bytes(b64)
            orig_path.write_bytes(data)
            return orig_path
        except Exception:
            return None

    if url.startswith("http://") or url.startswith("https://"):
        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "Project-AURA/1.0 (Quickshell Music Player)"},
            )
            with urllib.request.urlopen(req, timeout=6) as resp:
                data = resp.read(15 * 1024 * 1024)
            if data:
                orig_path.write_bytes(data)
                return orig_path
        except Exception:
            return None

    return None


def handle_artwork(args: argparse.Namespace) -> dict[str, Any]:
    cache_dir = Path(args.cache_dir) if args.cache_dir else default_cache_dir()
    art_dir = cache_dir / "artwork"
    art_dir.mkdir(parents=True, exist_ok=True)

    pixel_size = max(12, min(128, int(args.pixel_size)))
    src = resolve_source_image(args.url, art_dir)
    if src is None or not src.exists():
        return {"ok": False, "error": "artwork_unavailable"}

    key = hashlib.sha1(f"{src}:{src.stat().st_mtime_ns}".encode("utf-8")).hexdigest()
    orig_png = art_dir / f"orig_{key}.png"
    pixel_png = art_dir / f"px_{key}_{pixel_size}.png"
    meta_json = art_dir / f"meta_{key}.json"

    # Normalize original to PNG for reliable QML loading
    if not orig_png.is_file() or orig_png.stat().st_size == 0:
        proc = subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(src), "-frames:v", "1", str(orig_png)],
            capture_output=True,
            timeout=10,
        )
        if proc.returncode != 0 or not orig_png.is_file():
            return {"ok": False, "error": "ffmpeg_decode_failed"}

    # Generate crisp pixelated artwork using nearest-neighbor downscale + upscale
    if not pixel_png.is_file() or pixel_png.stat().st_size == 0:
        vf = (
            f"crop='min(iw,ih)':'min(iw,ih)',"
            f"scale={pixel_size}:{pixel_size}:flags=area,"
            f"scale=512:512:flags=neighbor"
        )
        proc = subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(orig_png), "-vf", vf, "-frames:v", "1", str(pixel_png)],
            capture_output=True,
            timeout=10,
        )
        if proc.returncode != 0 or not pixel_png.is_file():
            pixel_png = orig_png

    if meta_json.is_file():
        try:
            palette_data = json.loads(meta_json.read_text(encoding="utf-8"))
        except Exception:
            palette_data = None
    else:
        palette_data = None

    if palette_data is None:
        raw_proc = subprocess.run(
            [
                "ffmpeg", "-loglevel", "error", "-i", str(orig_png),
                "-vf", "scale=24:24:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1",
            ],
            capture_output=True,
            timeout=10,
        )
        palette_data = extract_palette_from_rgb_bytes(raw_proc.stdout if raw_proc.returncode == 0 else b"")
        try:
            meta_json.write_text(json.dumps(palette_data), encoding="utf-8")
        except Exception:
            pass

    return {
        "ok": True,
        "original": str(orig_png),
        "pixelated": str(pixel_png),
        **palette_data,
    }


LRC_TIME_RE = re.compile(r"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]")
LRC_OFFSET_RE = re.compile(r"\[offset:\s*([+-]?\d+)\s*\]", re.IGNORECASE)
LRC_META_RE = re.compile(r"^\[[a-zA-Z]+:.*\]$")


def parse_lrc(lrc_text: str) -> tuple[list[dict[str, Any]], bool]:
    """Parses LRC text into sorted [{time, text}] entries. Returns (lines, is_synced)."""
    if not lrc_text or not lrc_text.strip():
        return [], False

    offset_sec = 0.0
    off_m = LRC_OFFSET_RE.search(lrc_text)
    if off_m:
        try:
            offset_sec = int(off_m.group(1)) / 1000.0
        except ValueError:
            offset_sec = 0.0

    synced_lines: list[dict[str, Any]] = []
    unsynced_lines: list[dict[str, Any]] = []

    for raw_line in lrc_text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        matches = list(LRC_TIME_RE.finditer(line))
        if matches:
            lyric_body = LRC_TIME_RE.sub("", line).strip()
            for m in matches:
                mins = int(m.group(1))
                secs = int(m.group(2))
                frac_str = m.group(3) or "0"
                if len(frac_str) == 1:
                    frac = int(frac_str) / 10.0
                elif len(frac_str) == 2:
                    frac = int(frac_str) / 100.0
                else:
                    frac = int(frac_str[:3]) / 1000.0
                t = max(0.0, mins * 60.0 + secs + frac - offset_sec)
                synced_lines.append({"time": round(t, 3), "text": lyric_body if lyric_body else "♪"})
        elif not LRC_META_RE.match(line):
            unsynced_lines.append({"time": -1.0, "text": line})

    if synced_lines:
        synced_lines.sort(key=lambda item: item["time"])
        return synced_lines, True

    return unsynced_lines, False


def find_local_lrc(track_url: str, artist: str, title: str) -> str | None:
    candidates: list[Path] = []
    if track_url.startswith("file://"):
        parsed = urllib.parse.urlparse(track_url)
        audio_path = Path(urllib.parse.unquote(parsed.path))
        if audio_path.parent.is_dir():
            candidates.append(audio_path.with_suffix(".lrc"))
    elif os.path.isabs(track_url):
        audio_path = Path(track_url)
        candidates.append(audio_path.with_suffix(".lrc"))

    home = Path(os.path.expanduser("~"))
    if artist and title:
        safe = f"{artist} - {title}".replace("/", "_")
        candidates.append(home / ".lyrics" / f"{safe}.lrc")
        candidates.append(home / "Music" / "lyrics" / f"{safe}.lrc")
    if title:
        safe_title = title.replace("/", "_")
        candidates.append(home / ".lyrics" / f"{safe_title}.lrc")

    for cand in candidates:
        if cand.is_file():
            try:
                return cand.read_text(encoding="utf-8", errors="replace")
            except Exception:
                continue
    return None


def extract_embedded_lyrics(track_url: str) -> str | None:
    local_path = None
    if track_url.startswith("file://"):
        local_path = urllib.parse.unquote(urllib.parse.urlparse(track_url).path)
    elif os.path.isabs(track_url):
        local_path = track_url
    if not local_path or not os.path.isfile(local_path):
        return None

    try:
        proc = subprocess.run(
            ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", local_path],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if proc.returncode != 0:
            return None
        info = json.loads(proc.stdout)
        tags = info.get("format", {}).get("tags", {})
        for k, v in tags.items():
            kl = k.lower()
            if kl.startswith("lyrics") or kl == "unsyncedlyrics" or kl == "syncedlyrics":
                if isinstance(v, str) and v.strip():
                    return v
    except Exception:
        return None
    return None


def fetch_lrclib(title: str, artist: str, album: str, duration: float) -> tuple[str | None, bool]:
    if not title:
        return None, False

    params = {"track_name": title}
    if artist:
        params["artist_name"] = artist
    if album:
        params["album_name"] = album
    if duration > 1.0:
        params["duration"] = str(int(round(duration)))

    headers = {"User-Agent": "Project-AURA/1.0 (https://github.com/aura)"}
    url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(params)

    try:
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        if data.get("syncedLyrics"):
            return data["syncedLyrics"], True
        if data.get("plainLyrics"):
            return data["plainLyrics"], False
    except Exception:
        pass

    # Search fallback if exact duration/album match missed
    try:
        q = f"{artist} {title}".strip()
        s_url = "https://lrclib.net/api/search?" + urllib.parse.urlencode({"q": q})
        req = urllib.request.Request(s_url, headers=headers)
        with urllib.request.urlopen(req, timeout=5) as resp:
            results = json.loads(resp.read().decode("utf-8"))
        if isinstance(results, list) and results:
            for item in results:
                if item.get("syncedLyrics"):
                    return item["syncedLyrics"], True
            for item in results:
                if item.get("plainLyrics"):
                    return item["plainLyrics"], False
    except Exception:
        pass

    return None, False


def handle_lyrics(args: argparse.Namespace) -> dict[str, Any]:
    title = (args.title or "").strip()
    artist = (args.artist or "").strip()
    album = (args.album or "").strip()
    duration = float(args.duration or 0.0)
    track_url = (args.track_url or "").strip()

    if not title and not track_url:
        return {"ok": False, "synced": False, "source": "none", "lines": []}

    cache_dir = Path(args.cache_dir) if args.cache_dir else default_cache_dir()
    lyrics_dir = cache_dir / "lyrics"
    lyrics_dir.mkdir(parents=True, exist_ok=True)

    # 1. Local .lrc
    local_lrc = find_local_lrc(track_url, artist, title)
    if local_lrc:
        lines, synced = parse_lrc(local_lrc)
        if lines:
            return {"ok": True, "synced": synced, "source": "local-lrc", "lines": lines}

    # 2. Embedded metadata tag
    embedded = extract_embedded_lyrics(track_url)
    if embedded:
        lines, synced = parse_lrc(embedded)
        if lines:
            return {"ok": True, "synced": synced, "source": "embedded", "lines": lines}

    # 3. Disk cache
    cache_key = hashlib.sha1(f"{artist.lower()}::{title.lower()}".encode("utf-8")).hexdigest()
    cache_file = lyrics_dir / f"{cache_key}.json"
    if cache_file.is_file():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("lines"):
                cached["source"] = "cache"
                return cached
        except Exception:
            pass

    # 4. Online LRCLIB lookup (if not disabled)
    if not args.offline:
        raw_lrc, _ = fetch_lrclib(title, artist, album, duration)
        if raw_lrc:
            lines, synced = parse_lrc(raw_lrc)
            if lines:
                payload = {"ok": True, "synced": synced, "source": "lrclib", "lines": lines}
                try:
                    cache_file.write_text(json.dumps(payload), encoding="utf-8")
                except Exception:
                    pass
                return payload

    return {"ok": False, "synced": False, "source": "none", "lines": []}


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="Project AURA helper CLI")
    sub = p.add_subparsers(dest="cmd", required=True)

    art = sub.add_parser("artwork", help="Fetch, cache, pixelate artwork and extract colors")
    art.add_argument("--url", required=True)
    art.add_argument("--pixel-size", type=int, default=32)
    art.add_argument("--cache-dir", default="")

    lyr = sub.add_parser("lyrics", help="Resolve and parse LRC or plain lyrics")
    lyr.add_argument("--title", default="")
    lyr.add_argument("--artist", default="")
    lyr.add_argument("--album", default="")
    lyr.add_argument("--duration", type=float, default=0.0)
    lyr.add_argument("--track-url", default="")
    lyr.add_argument("--cache-dir", default="")
    lyr.add_argument("--offline", action="store_true")

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    if args.cmd == "artwork":
        result = handle_artwork(args)
    elif args.cmd == "lyrics":
        result = handle_lyrics(args)
    else:
        result = {"ok": False, "error": "unknown_command"}
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
