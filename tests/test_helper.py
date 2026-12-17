#!/usr/bin/env python3
"""Unit tests for Project AURA helper service."""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "services"))
import aura_helper  # noqa: E402


class TestAuraHelper(unittest.TestCase):
    def test_parse_lrc_synced_and_multi(self):
        lrc = """
[ar:AURA Artist]
[ti:Neon Pulse]
[offset:500]
[00:02.50][00:15.000]Chorus line
[00:05.50]Second line
"""
        lines, synced = aura_helper.parse_lrc(lrc)
        self.assertTrue(synced)
        self.assertEqual(len(lines), 3)
        self.assertAlmostEqual(lines[0]["time"], 2.0, places=2)
        self.assertEqual(lines[0]["text"], "Chorus line")
        self.assertAlmostEqual(lines[1]["time"], 5.0, places=2)
        self.assertEqual(lines[1]["text"], "Second line")
        self.assertAlmostEqual(lines[2]["time"], 14.5, places=2)
        self.assertEqual(lines[2]["text"], "Chorus line")

    def test_parse_lrc_unsynced_fallback(self):
        plain = "Line one\n\nLine two\n"
        lines, synced = aura_helper.parse_lrc(plain)
        self.assertFalse(synced)
        self.assertEqual(len(lines), 2)
        self.assertEqual(lines[0]["text"], "Line one")
        self.assertEqual(lines[1]["text"], "Line two")

    def test_palette_extraction(self):
        # 8x8 cyan + magenta pixels
        raw = bytearray()
        for i in range(64):
            if i < 40:
                raw.extend([0, 230, 255])
            else:
                raw.extend([255, 30, 140])
        res = aura_helper.extract_palette_from_rgb_bytes(bytes(raw))
        self.assertTrue(res["bg"].startswith("#"))
        self.assertTrue(res["accent"].startswith("#"))
        self.assertTrue(res["secondary"].startswith("#"))
        self.assertGreaterEqual(len(res["palette"]), 3)

    def test_artwork_pipeline_with_ffmpeg(self):
        with tempfile.TemporaryDirectory() as tmp:
            src_img = Path(tmp) / "cover.png"
            cache_dir = Path(tmp) / "cache"
            # Generate a 128x128 gradient test image via ffmpeg
            proc = subprocess.run(
                [
                    "ffmpeg", "-y", "-loglevel", "error",
                    "-f", "lavfi", "-i", "color=c=#ff2a85:s=128x128:d=1",
                    "-frames:v", "1", str(src_img),
                ],
                capture_output=True,
            )
            self.assertEqual(proc.returncode, 0)

            args = SimpleNamespace(
                url=f"file://{src_img}",
                pixel_size=24,
                cache_dir=str(cache_dir),
            )

            out = aura_helper.handle_artwork(args)
            self.assertTrue(out["ok"])
            self.assertTrue(os.path.isfile(out["original"]))
            self.assertTrue(os.path.isfile(out["pixelated"]))
            self.assertTrue(out["accent"].startswith("#"))

    def test_local_lrc_lookup(self):
        with tempfile.TemporaryDirectory() as tmp:
            song = Path(tmp) / "track.flac"
            lrc = Path(tmp) / "track.lrc"
            song.write_bytes(b"")
            lrc.write_text("[00:01.00]Hello Pixel World\n", encoding="utf-8")

            args = SimpleNamespace(
                title="Track",
                artist="Artist",
                album="",
                duration=120.0,
                track_url=f"file://{song}",
                cache_dir=str(Path(tmp) / "cache"),
                offline=True,
            )

            res = aura_helper.handle_lyrics(args)
            self.assertTrue(res["ok"])
            self.assertTrue(res["synced"])
            self.assertEqual(res["source"], "local-lrc")
            self.assertEqual(res["lines"][0]["text"], "Hello Pixel World")


if __name__ == "__main__":
    unittest.main()
