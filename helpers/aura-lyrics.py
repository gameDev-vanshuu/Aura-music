#!/usr/bin/env python3
"""AURA lyrics helper: local LRC files, then the LRCLIB database (cached).

Usage:
    aura-lyrics.py --artist A --title T [--album AL] [--duration 213.4]
                   [--track-url file:///music/song.flac] --cache <dir>

Prints one JSON object on stdout:
    {"ok": true, "source": "local|lrclib|cache", "synced": true,
     "instrumental": false, "lines": [{"t": 12.34, "x": "line text"}, ...]}
    {"ok": false, "source": "none", "lines": []}

Only the Python standard library and curl are used.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.parse

USER_AGENT = "AURA/1.0 (Quickshell music player)"
LRCLIB = "https://lrclib.net/api"
TS_RE = re.compile(r"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]")
TAG_RE = re.compile(r"^\[(ar|ti|al|by|au|re|ve|length|offset):(.*)\]$", re.I)


def config_dir():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"), "aura")


def parse_lrc(text):
    """Return (lines, plain_lines). lines = [{'t': float, 'x': str}] sorted."""
    offset = 0.0
    lines = []
    plain = []
    for raw in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        line = raw.strip()
        if not line:
            continue
        m = TAG_RE.match(line)
        if m:
            if m.group(1).lower() == "offset":
                try:
                    offset = float(m.group(2).strip()) / 1000.0
                except ValueError:
                    pass
            continue
        stamps = list(TS_RE.finditer(line))
        if not stamps:
            plain.append(TS_RE.sub("", line).strip())
            continue
        body = TS_RE.sub("", line).strip()
        if not body:
            continue
        for st in stamps:
            mins = int(st.group(1))
            secs = float(st.group(2))
            frac = st.group(3)
            if frac is not None:
                secs += float("0." + frac) if len(frac) <= 3 else float(frac) / 1000.0
            t = mins * 60.0 + secs - offset
            lines.append({"t": round(max(0.0, t), 2), "x": body})
    lines.sort(key=lambda d: d["t"])
    # merge duplicates at the same timestamp
    merged = []
    for item in lines:
        if merged and abs(merged[-1]["t"] - item["t"]) < 0.05:
            if item["x"] not in merged[-1]["x"]:
                merged[-1]["x"] += " / " + item["x"]
        else:
            merged.append(item)
    return merged, plain


def sanitize(name):
    return re.sub(r'[\\/:*?"<>|]+', "_", name).strip()


def find_local(artist, title, track_url):
    names = []
    if artist and title:
        names.append("%s - %s.lrc" % (sanitize(artist), sanitize(title)))
        names.append("%s - %s.LRC" % (sanitize(artist), sanitize(title)))
    if title:
        names.append("%s.lrc" % sanitize(title))
    dirs = [os.path.join(config_dir(), "lyrics")]
    candidates = []
    if track_url and track_url.startswith("file://"):
        p = urllib.parse.unquote(urllib.parse.urlparse(track_url).path)
        d = os.path.dirname(p)
        candidates.append(os.path.splitext(p)[0] + ".lrc")
        if d:
            dirs.insert(0, d)
    for d in dirs:
        for n in names:
            candidates.append(os.path.join(d, n))
    for c in candidates:
        try:
            if os.path.isfile(c):
                with open(c, "r", encoding="utf-8", errors="replace") as f:
                    return c, f.read()
        except OSError:
            pass
    # case-insensitive directory scan as a fallback
    for d in dirs:
        try:
            entries = os.listdir(d)
        except OSError:
            continue
        low = {e.lower(): e for e in entries}
        for n in names:
            if n.lower() in low:
                try:
                    with open(os.path.join(d, low[n.lower()]), "r", encoding="utf-8", errors="replace") as f:
                        return os.path.join(d, low[n.lower()]), f.read()
                except OSError:
                    pass
    return None, None


def curl_json(args, timeout=15):
    curl = shutil.which("curl")
    if not curl:
        return None
    try:
        r = subprocess.run([curl, "-fsS", "--max-time", str(timeout), "-A", USER_AGENT,
                            "-H", "Accept: application/json"] + args,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout + 3)
    except Exception:
        return None
    if r.returncode != 0:
        return None
    try:
        return json.loads(r.stdout.decode("utf-8", "replace"))
    except Exception:
        return None


def clean_title(t):
    t = re.sub(r"[\(\[][^\)\]]*(official|video|audio|lyric|remaster|live|hd|mv|clip)[^\)\]]*[\)\]]", "", t, flags=re.I)
    t = re.sub(r"\s*[\(\[]?(feat|ft)\.?\s+[^\)\]]+[\)\]]?", "", t, flags=re.I)
    return re.sub(r"\s+", " ", t).strip()


def result_from(obj, source):
    if not obj:
        return None
    synced = obj.get("syncedLyrics") or ""
    plain = obj.get("plainLyrics") or ""
    if (obj.get("instrumental") is True) and not synced.strip():
        return {"ok": True, "source": source, "synced": False, "instrumental": True, "lines": []}
    lines, plain_from_lrc = parse_lrc(synced) if synced.strip() else ([], [])
    if lines:
        return {"ok": True, "source": source, "synced": True, "instrumental": False, "lines": lines}
    if plain.strip():
        pl = [{"t": -1.0, "x": ln.strip()} for ln in plain.split("\n") if ln.strip()]
        return {"ok": True, "source": source, "synced": False, "instrumental": False, "lines": pl}
    if plain_from_lrc:
        return {"ok": True, "source": source, "synced": False, "instrumental": False,
                "lines": [{"t": -1.0, "x": x} for x in plain_from_lrc]}
    return None


def fetch_online(artist, title, album, duration):
    # /get: exact match with duration
    args = ["--get"]
    for k, v in (("artist_name", artist), ("track_name", title), ("album_name", album)):
        if v:
            args += ["--data-urlencode", "%s=%s" % (k, v)]
    if duration and duration > 5:
        args += ["--data-urlencode", "duration=%d" % int(round(duration))]
    args.append(LRCLIB + "/get")
    obj = curl_json(args)
    if isinstance(obj, dict) and obj.get("syncedLyrics"):
        return result_from(obj, "lrclib"), obj

    # search fallback (with a cleaned title)
    best, best_score = None, 1e9
    for q_title in [title, clean_title(title)]:
        args = ["--get", "--data-urlencode", "track_name=%s" % q_title,
                "--data-urlencode", "artist_name=%s" % artist, LRCLIB + "/search"]
        res = curl_json(args)
        if not isinstance(res, list):
            continue
        for item in res[:30]:
            if not isinstance(item, dict) or not item.get("syncedLyrics"):
                continue
            score = 0.0
            if duration and item.get("duration"):
                score += abs(float(item["duration"]) - duration)
            nm = (item.get("trackName") or "").lower()
            if nm and (nm == title.lower() or nm == q_title.lower()):
                score -= 2.0
            if score < best_score:
                best, best_score = item, score
        if best is not None:
            return result_from(best, "lrclib"), best
    if isinstance(obj, dict) and obj.get("plainLyrics"):
        return result_from(obj, "lrclib"), obj
    return None, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--artist", default="")
    ap.add_argument("--title", default="")
    ap.add_argument("--album", default="")
    ap.add_argument("--duration", type=float, default=0.0)
    ap.add_argument("--track-url", default="")
    ap.add_argument("--cache", required=True)
    args = ap.parse_args()

    artist = (args.artist or "").strip()
    title = (args.title or "").strip()

    def emit(obj):
        print(json.dumps(obj, ensure_ascii=False, separators=(",", ":")))
        return 0

    # 1. local LRC always wins
    path, text = find_local(artist, title, args.track_url)
    if text:
        lines, plain = parse_lrc(text)
        if lines:
            return emit({"ok": True, "source": "local", "synced": True, "instrumental": False, "lines": lines})
        if plain:
            return emit({"ok": True, "source": "local", "synced": False, "instrumental": False,
                         "lines": [{"t": -1.0, "x": x} for x in plain]})

    if not title:
        return emit({"ok": False, "source": "none", "synced": False, "lines": [], "error": "no track title"})

    os.makedirs(args.cache, exist_ok=True)
    key = hashlib.sha1(("%s|%s|%s" % (artist.lower(), title.lower(), args.album.lower())).encode("utf-8")).hexdigest()[:16]
    cache_file = os.path.join(args.cache, "lyrics_%s.json" % key)
    try:
        if os.path.isfile(cache_file):
            age = time.time() - os.path.getmtime(cache_file)
            with open(cache_file, "r", encoding="utf-8") as f:
                cached = json.load(f)
            ttl = 14 * 86400 if cached.get("ok") else 2 * 3600
            if age < ttl:
                out = dict(cached)
                out["source"] = "cache" if cached.get("ok") else "none"
                if not cached.get("ok"):
                    out.setdefault("lines", [])
                return emit(out)
    except Exception:
        pass

    res = None
    try:
        res, _raw = fetch_online(artist, title, args.album, args.duration)
    except Exception as e:
        res = None
        sys.stderr.write("aura-lyrics: lookup error: %s\n" % e)

    if res is None:
        res = {"ok": False, "source": "none", "synced": False, "lines": []}
        try:
            with open(cache_file + ".tmp", "w", encoding="utf-8") as f:
                json.dump(res, f, ensure_ascii=False)
            os.replace(cache_file + ".tmp", cache_file)
        except OSError:
            pass
        return emit(res)
    try:
        with open(cache_file + ".tmp", "w", encoding="utf-8") as f:
            json.dump(res, f, ensure_ascii=False)
        os.replace(cache_file + ".tmp", cache_file)
    except OSError:
        pass
    return emit(res)


if __name__ == "__main__":
    sys.exit(main())
