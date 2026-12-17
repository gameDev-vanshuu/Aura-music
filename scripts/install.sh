#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_DIR="$HOME/.local/bin"
RUNTIME="$XDG_DATA_HOME/aura"
PROFILE="$XDG_CONFIG_HOME/quickshell/aura"
DESKTOP="$XDG_DATA_HOME/applications/aura.desktop"
FONTS="$XDG_DATA_HOME/fonts/aura"
BACKUP="$XDG_DATA_HOME/aura-backup-$(date +%Y%m%d-%H%M%S)-$$"
MOVED=()
INSTALLED=()
SUCCESS=0

die() { echo "AURA installer: ERROR: $*" >&2; exit 1; }

[[ ! -e "$BACKUP" && ! -L "$BACKUP" ]] || die "Backup path already exists: $BACKUP"

rollback() {
    rc=$?
    trap - EXIT
    set +e
    if (( SUCCESS == 0 )); then
        echo "AURA: Installation failed. Rolling back..."
        for item in "${INSTALLED[@]}"; do rm -rf -- "$item"; done
        for i in "${!MOVED[@]}"; do
            original="${MOVED[$i]}"
            saved="${BACKUP}${original}"
            if [[ -e "$saved" || -L "$saved" ]]; then
                mkdir -p "$(dirname "$original")"
                mv -- "$saved" "$original"
            fi
        done
        echo "AURA: Rollback finished. Backup: $BACKUP"
    fi
    exit "$rc"
}
trap rollback EXIT

echo "==> Checking dependencies..."
for cmd in qs g++ make pkg-config ffmpeg ffprobe python3; do
    command -v "$cmd" >/dev/null 2>&1 || die "Missing command: $cmd"
done
pkg-config --exists libpipewire-0.3 fftw3f || die "Missing PipeWire or FFTW3f development libraries."

for path in quickshell assets helpers services scripts docs; do
    [[ -d "$SOURCE_DIR/$path" ]] || die "Missing project directory: $path"
done
for path in scripts/aura scripts/aura-ctl scripts/uninstall.sh; do
    [[ -f "$SOURCE_DIR/$path" ]] || die "Missing project file: $path"
done

echo "==> Building audio engine..."
make -C "$SOURCE_DIR" all
[[ -x "$SOURCE_DIR/bin/aura-audio" ]] || die "Audio engine build failed."

mkdir -p "$BIN_DIR" "$XDG_CONFIG_HOME/quickshell" "$XDG_DATA_HOME/applications"

echo "==> Checking existing AURA installation..."
if [[ -e "$RUNTIME" || -L "$RUNTIME" ]]; then
    [[ -d "$RUNTIME" && ! -L "$RUNTIME" ]] || die "Runtime path is not a normal directory: $RUNTIME"
    if [[ ! -f "$RUNTIME/.aura-managed" && ! -f "$RUNTIME/bin/aura-audio" && ! -f "$RUNTIME/services/aura_helper.py" ]]; then
        die "Existing runtime cannot be verified as AURA. Refusing to replace it."
    fi
fi

if [[ -e "$PROFILE" || -L "$PROFILE" ]]; then
    [[ -L "$PROFILE" ]] || die "Quickshell profile exists and is not a symlink: $PROFILE"
    target="$(readlink -f "$PROFILE" 2>/dev/null || true)"
    [[ "$target" == "$SOURCE_DIR/quickshell" || "$target" == "$RUNTIME/quickshell" ]] || die "Profile symlink points elsewhere: $target"
fi

OLD_CTL="$BIN_DIR/aura-ctl"
if [[ -e "$OLD_CTL" || -L "$OLD_CTL" ]]; then
    [[ -f "$OLD_CTL" && ! -L "$OLD_CTL" ]] || die "Existing aura-ctl is not a regular file."
    grep -q "Project AURA" "$OLD_CTL" || grep -q "AURA_MANAGED_LAUNCHER" "$OLD_CTL" || die "Existing aura-ctl is not verified as AURA."
fi

OLD_AURA="$BIN_DIR/aura"
if [[ -e "$OLD_AURA" || -L "$OLD_AURA" ]]; then
    [[ -f "$OLD_AURA" && ! -L "$OLD_AURA" ]] || die "Existing aura launcher is not a regular file."
    grep -q "AURA_MANAGED_LAUNCHER" "$OLD_AURA" || die "Existing aura launcher is not verified as AURA."
fi

if [[ -e "$DESKTOP" || -L "$DESKTOP" ]]; then
    [[ -f "$DESKTOP" && ! -L "$DESKTOP" ]] || die "Existing desktop entry is not a regular file."
    if ! grep -q "X-AURA-Managed=true" "$DESKTOP"; then
        grep -Fq "Name=AURA Music Player" "$DESKTOP" || die "Existing desktop entry is not verified as AURA."
        grep -Fq "Exec=$OLD_CTL toggle" "$DESKTOP" || die "Existing desktop entry launcher does not match AURA."
    fi
fi
if [[ -e "$FONTS" || -L "$FONTS" ]]; then
    [[ -f "$FONTS/.aura-managed" ]] || die "Existing AURA font directory is not marked as managed."
fi

backup_item() {
    original="$1"
    if [[ -e "$original" || -L "$original" ]]; then
        mkdir -p "$BACKUP$(dirname "$original")"
        mv -- "$original" "$BACKUP$original"
        MOVED+=("$original")
    fi
}

echo "==> Backing up previous AURA installation..."
backup_item "$RUNTIME"
backup_item "$PROFILE"
backup_item "$OLD_CTL"
backup_item "$OLD_AURA"
backup_item "$DESKTOP"
backup_item "$FONTS"

echo "==> Installing complete runtime..."
mkdir -p "$RUNTIME"
INSTALLED+=("$RUNTIME")
cp -a "$SOURCE_DIR/quickshell" "$RUNTIME/"
cp -a "$SOURCE_DIR/assets" "$RUNTIME/"
cp -a "$SOURCE_DIR/helpers" "$RUNTIME/"
cp -a "$SOURCE_DIR/services" "$RUNTIME/"
cp -a "$SOURCE_DIR/scripts" "$RUNTIME/"
cp -a "$SOURCE_DIR/docs" "$RUNTIME/"
mkdir -p "$RUNTIME/bin"
install -m 755 "$SOURCE_DIR/bin/aura-audio" "$RUNTIME/bin/aura-audio"
touch "$RUNTIME/.aura-managed"

echo "==> Installing launchers and isolated Quickshell profile..."
INSTALLED+=("$OLD_AURA")
install -m 755 "$SOURCE_DIR/scripts/aura" "$OLD_AURA"
INSTALLED+=("$OLD_CTL")
install -m 755 "$SOURCE_DIR/scripts/aura-ctl" "$OLD_CTL"
ln -s "$RUNTIME/quickshell" "$PROFILE"
INSTALLED+=("$PROFILE")

echo "==> Installing bundled fonts..."
mkdir -p "$FONTS"
INSTALLED+=("$FONTS")
touch "$FONTS/.aura-managed"
for font in PressStart2P-Regular.ttf VT323-Regular.ttf; do
    if [[ -f "$SOURCE_DIR/assets/fonts/$font" ]]; then install -m 644 "$SOURCE_DIR/assets/fonts/$font" "$FONTS/$font"; fi
done
for license in OFL.txt OFL-VT323.txt; do
    if [[ -f "$SOURCE_DIR/assets/fonts/$license" ]]; then install -m 644 "$SOURCE_DIR/assets/fonts/$license" "$FONTS/$license"; fi
done

INSTALLED+=("$DESKTOP")
cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=AURA Music Player
Comment=Pixel-art music player and audio visualizer
Exec=$OLD_AURA
Icon=multimedia-player
Terminal=false
Categories=AudioVideo;Audio;Player;
X-AURA-Managed=true
EOF

SUCCESS=1
trap - EXIT

echo
echo "AURA installed successfully."
echo "Backup retained at: $BACKUP"
echo "Launch with: aura"
echo "Controller: aura-ctl status"
echo "No Hyprland configuration was changed."
