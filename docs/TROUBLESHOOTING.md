# Project AURA — Troubleshooting Guide

## 1. Visualizer shows `PW:WAIT` or `PW:IDLE` with no bar movement

- **Check PipeWire & WirePlumber are running:**
  ```bash
  systemctl --user status pipewire pipewire-pulse wireplumber
  ```
- **Test `aura-audio` directly in a terminal while music is playing:**
  ```bash
  "$HOME/Projects/Aura music player/bin/aura-audio" --fps 15
  ```
  You should see JSON lines with `"connected":true,"active":true` and changing `bars` arrays.
- **Targeting a specific sink/node:**
  List PipeWire audio nodes with `pw-dump Node | grep -E 'node.name|media.class'` and run `aura-audio --target <node-name>` to verify capture.
- **Increase Sensitivity:**
  If your player volume is low, open tab `[3] THEME & DSP` and raise `SENSITIVITY` (e.g. `1.8x` – `2.5x`).

## 2. No MPRIS players detected (`NO MPRIS PLAYER`)

- **Verify D-Bus MPRIS services are visible:**
  ```bash
  busctl --user list | grep org.mpris.MediaPlayer2
  ```
- **Browsers (Firefox / Chromium / Chrome):**
  - Ensure media hardware keys / MPRIS integration is enabled (Firefox `media.hardwaremediakeys.enabled = true` in `about:config`; Chromium `#hardware-media-key-handling` enabled).
  - Browsers only expose an MPRIS session while an audio/video tab is active or recently played.
- **MPV:**
  MPV does not expose MPRIS by default unless the `mpv-mpris` plugin is installed:
  ```bash
  sudo pacman -S mpv-mpris
  ```

## 3. Album artwork is missing or not pixelated

- Confirm `ffmpeg` works (`ffmpeg -version`).
- Check the helper directly:
  ```bash
  python3 "$HOME/Projects/Aura music player/services/aura_helper.py" artwork --url "file:///path/to/cover.jpg" --pixel-size 32
  ```
- Clear cached artwork if a stale entry was stored:
  ```bash
  rm -rf ~/.cache/aura/artwork
  ```

## 4. Lyrics show `[ NO LYRICS FOUND ]`

- **Local LRC:** Place `<song_filename>.lrc` next to your audio file or `~/.lyrics/<Artist> - <Title>.lrc`.
- **Embedded Lyrics:** `ffprobe` automatically inspects embedded `lyrics` / `LYRICS` tags in FLAC/MP3/M4A files.
- **Online LRCLIB:** Ensure `LRCLIB: ON` is enabled in `[3] THEME & DSP` and you have internet access.
  Test manually:
  ```bash
  python3 "$HOME/Projects/Aura music player/services/aura_helper.py" lyrics --title "Track" --artist "Artist"
  ```

## 5. `aura-ctl` not found or Quickshell fails to start

- Ensure `~/.local/bin` is in your `$PATH`.
- Run AURA in foreground to inspect Quickshell logs:
  ```bash
  "$HOME/Projects/Aura music player/scripts/aura-ctl" run
  ```
- Verify `quickshell --version` and ensure no conflicting stale `aura` instance is stuck (`qs -c aura kill`).

## 6. Fonts look different from screenshots

- Check installed pixel fonts:
  ```bash
  fc-list : family | grep -iE "Pixelify|ArcadeClassic|Doto|Space Mono"
  ```
- Switch font families live in `[3] THEME & DSP`.
