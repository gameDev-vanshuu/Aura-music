# PROJECT AURA

**Retro pixel-art soul meets modern desktop technology.**

AURA is a standalone, pixel-art-inspired music player, synced lyrics deck, and real-time PipeWire audio visualizer built for **Quickshell** on **Arch Linux + Hyprland (Wayland)**. It runs completely isolated from existing desktop shell configurations (such as Illogical Impulse).

---

## Features

- **Native PipeWire + FFTW3f Audio Engine (`aura-audio`)**
  - Independent C++17 real-time capture from PipeWire default sink monitor (`PW_KEY_STREAM_CAPTURE_SINK`) — **does not use CAVA**.
  - Lock-free SPSC ring buffer, Hann windowing, FFTW3f real-to-complex FFT, logarithmic 35 Hz – 16.5 kHz band mapping, spectral-flux beat detection, and waveform downsampling.
  - Live runtime tuning (FPS, bar count, sensitivity, smoothing) over stdin without restarting the daemon, plus automatic low-CPU idle throttling.
- **5 Real-Time Pixel-Art Visualizer Modes + Idle Sprites**
  - `SPECTRUM` (LED segmented bars with falling peak-hold caps & optional mirror mode)
  - `WAVEFORM` (stepped pixel oscilloscope with phosphor echo trail)
  - `ORBIT` (circular radial pixel spectrum & beat-reactive core)
  - `PARTICLES` (`matrix` mode: audio-reactive rising pixel embers & pillars)
  - `DUAL` (combined spectrum bars + waveform + beat particles)
  - Animated pixel-art idle horizon when audio is paused or silent.
- **Universal MPRIS Integration (`Quickshell.Services.Mpris`)**
  - Automatic discovery and live switching between Spotify, VLC, MPV, Firefox, Chromium/Chrome, MPD, and other MPRIS players.
  - Play/Pause, Next, Previous, Seek (progress scrubbing & synced lyric click-to-seek), Shuffle, Loop, and Volume controls where supported.
  - Smooth interpolated position tracking & recently played track history.
- **Dynamic Pixelated Artwork & Adaptive Colours (`aura_helper.py` + `ColorQuantizer`)**
  - Supports `file://`, `http(s)://`, and `data:image/...` URIs with SHA1 disk caching.
  - Nearest-neighbor FFmpeg pixelation at configurable grid densities (`16px` – `64px`), optional pixel-grid overlay, retro scan-wipe track transitions, and animated pixel cassette fallback.
  - Dominant colour extraction driving **Album-Art Adaptive** gradients and accents.
- **Synchronized LRC Lyrics**
  - Lookup order: local `.lrc` file (alongside audio file or `~/.lyrics/`) -> embedded metadata via `ffprobe` -> disk cache -> online LRCLIB fallback (toggleable).
  - Full `[mm:ss.xx]` / `[mm:ss.xxx]` / `[offset:]` / multi-timestamp parsing, active line highlight, click-to-seek, manual scroll detection with `RESYNC`, and clean fallback UI.
- **Theme Engine & Customization**
  - 6 themes: **Cyberpunk Neon**, **Vaporwave**, **Retro Gameboy**, **Midnight Arcade**, **Pixel Sunset**, and **Album-Art Adaptive**.
  - Favorite themes strip, custom accent overrides, font switcher (`Pixelify Sans`, `ArcadeClassic`, `Doto`, `Space Mono`, `Iosevka Nerd Font Mono`), optional CRT scanlines, custom visualizer presets, and persistent JSON settings.
- **3 Display Modes & Hyprland Integration**
  - **Full Deck** (`full`), **Compact Mini-Player** (`mini`), and **Fullscreen Immersive Stage** (`fullscreen`).
  - `IpcHandler` (`aura-ctl`) and `GlobalShortcut` support.

---

<!-- AURA-GALLERY-START -->
## Gallery

### Themes

| Cyberpunk Neon | Vaporwave |
|---|---|
| ![Cyberpunk Neon](<images/Cyberpunk Neon.png>) | ![Vaporwave](<images/Vaporwave.png>) |

| Retro Gameboy | Midnight Arcade |
|---|---|
| ![Retro Gameboy](<images/Retro Gameboy.png>) | ![Midnight Arcade](<images/Midnight Arcade.png>) |

| Pixel Sunset | Album Art Adaptive |
|---|---|
| ![Pixel Sunset](<images/Pixel Sunset.png>) | ![Album Art Adaptive](<images/Album Art Adaptive.png>) |

### Display Modes

| Full Screen View | Floating Mini Player | Mini Player View |
|---|---|---|
| ![Fullscreen](<images/Full Screen View.png>) | ![Floating Mini Player](<images/Floating Mini Player.png>) | ![Mini Player](<images/Mini Player view.png>) |

### Visualizers

| Spectrum | Waveform |
|---|---|
| ![Spectrum](<images/Spectrun Visualizer.png>) | ![Waveform](<images/Waveform Visualizer.png>) |

| Orbit | Particles |
|---|---|
| ![Orbit](<images/Orbit Visualizer.png>) | ![Particles](<images/Particles Visualizer.png>) |

| Dual |
|---|
| ![Dual](<images/Dual Visualizer.png>) |

### Synchronized Lyrics

![Lyrics](<images/Lyrics.png>)

### Recently Played

![Recently Played History](<images/Recently Played History.png>)
<!-- AURA-GALLERY-END -->

## Project Structure

```
aura/
├── Makefile                        # Build & DSP test targets
├── bin/                            # Compiled binaries (aura-audio)
├── src/audio/
│   ├── dsp_processor.hpp           # Ring buffer, FFTW3f DSP, log bands, beat detector
│   └── aura_audio.cpp              # PipeWire thread-loop capture & JSON stdout streamer
├── services/
│   └── aura_helper.py              # Artwork caching/FFmpeg pixelation, palette extraction, LRC lyrics
├── quickshell/
│   ├── shell.qml                   # ShellRoot, IPC handler, Hyprland GlobalShortcuts
│   ├── Singletons/                 # Config, Theme, MprisService, AudioService, ArtworkService, LyricsService
│   ├── Components/                 # PixelFrame, PixelButton, PixelSlider, PixelArtDisplay, VisualizerCanvas,
│   │                               # CrtOverlay, PlayerControls, LyricsPanel, TrackHistoryPanel,
│   │                               # ThemeCustomizerPanel, MiniPlayer, FullscreenPlayer
│   └── Windows/
│       └── AuraMainWindow.qml      # Responsive main window & keyboard shortcuts
├── scripts/
│   ├── aura-ctl                    # CLI launcher & IPC controller
│   ├── install.sh                  # Non-destructive isolated installer
│   └── uninstall.sh                # Clean uninstaller
├── tests/
│   ├── test_audio_dsp.cpp          # C++ DSP unit tests
│   ├── test_helper.py              # Python helper unit tests
│   └── run_tests.sh                # Full test runner
└── docs/
    └── TROUBLESHOOTING.md          # Troubleshooting guide
```

---

## Dependencies (Arch Linux)

- `quickshell` (tested with Quickshell 0.3.2)
- `pipewire` (`libpipewire-0.3`, `libspa-0.2`) & `wireplumber`
- `fftw` (`fftw3f`)
- `ffmpeg` (`ffmpeg` & `ffprobe`)
- `python` (Python 3 stdlib only — no pip packages required)
- `gcc` / `make` / `pkgconf` (`base-devel`)
- Recommended pixel fonts: `Pixelify Sans`, `ArcadeClassic`, `Doto`, `Space Mono`

```bash
sudo pacman -S quickshell pipewire wireplumber fftw ffmpeg python base-devel
```

---

## Installation (Isolated — Safe for Illogical Impulse)

AURA installs as an isolated Quickshell profile at `~/.config/quickshell/aura`. It does not modify existing Quickshell profiles or your Hyprland configuration.

### Install from GitHub

```bash
curl -fsSL https://raw.githubusercontent.com/gameDev-vanshuu/Aura-music/main/install.sh | bash
```

### Install from a local clone

```bash
./scripts/install.sh
```

## Usage & Shortcuts

### CLI (`aura`)

```bash
aura                  # Toggle AURA
aura launch           # Start AURA
aura toggle           # Show/hide AURA
aura mini             # Switch to Mini-Player
aura full             # Switch to Full Deck
aura fullscreen       # Immersive fullscreen
aura play-pause       # Toggle playback
aura next             # Next track
aura prev             # Previous track
aura vis              # Cycle visualizer
aura theme            # Cycle theme
aura status           # Show status
aura stop             # Stop AURA
aura --help           # Show help
```

The `aura-ctl` command is also available as a direct controller.

### In-App Keyboard Shortcuts

| Key | Action |
|---|---|
| `Space` | Play / Pause |
| `N` / `Shift+Right` | Next track |
| `P` / `B` / `Shift+Left` | Previous track |
| `Left` / `Right` | Seek -5s / +5s |
| `V` | Cycle visualizer mode |
| `T` | Cycle theme |
| `F` | Cycle display modes (Mini-Player → Full Deck → Fullscreen Stage) |
| `C` | Toggle CRT scanline effect |
| `1` / `2` / `3` | Switch panel tab (Lyrics / History / Theme & DSP) |
| `Esc` | Return to Full Deck; hide AURA from Full Deck |

### Optional Hyprland Keybinds

Add to your `~/.config/hypr/hyprland.conf` if desired:

```ini
bind = SUPER, A, exec, ~/.local/bin/aura-ctl toggle
bind = SUPER SHIFT, A, exec, ~/.local/bin/aura-ctl mini
```

---

## Uninstallation

```bash
aura uninstall
```

To also clear cached artwork and lyrics:

```bash
aura uninstall --purge-cache
```

Uninstallation preserves your project source and installation backups. It does not modify Hyprland configuration.

---

## Testing

Run the complete test suite from the project root:

```bash
./tests/run_tests.sh
```
