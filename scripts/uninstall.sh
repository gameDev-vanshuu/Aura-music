#!/usr/bin/env bash
set -euo pipefail

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

PROFILE="$XDG_CONFIG_HOME/quickshell/aura"
RUNTIME="$XDG_DATA_HOME/aura"
BIN_DIR="$HOME/.local/bin"
AURA="$BIN_DIR/aura"
CTL="$BIN_DIR/aura-ctl"
DESKTOP="$XDG_DATA_HOME/applications/aura.desktop"
FONTS="$XDG_DATA_HOME/fonts/aura"

if (( $# > 1 )) || [[ "${1:-}" != "" && "${1:-}" != "--purge-cache" ]]; then
    echo "Usage: aura uninstall [--purge-cache]" >&2
    exit 2
fi

PROFILE_MANAGED=0
if [[ -L "$PROFILE" ]]; then
    TARGET="$(readlink -f "$PROFILE" 2>/dev/null || true)"
    if [[ "$TARGET" == "$RUNTIME/quickshell" ]]; then
        PROFILE_MANAGED=1
    fi
fi

if (( PROFILE_MANAGED )); then
    echo "==> Stopping AURA..."
    if command -v qs >/dev/null 2>&1; then
        qs -c aura kill >/dev/null 2>&1 || true
    fi
    rm -f -- "$PROFILE"
    echo "Removed managed Quickshell profile."
fi

if [[ -d "$RUNTIME" && ! -L "$RUNTIME" && -f "$RUNTIME/.aura-managed" ]]; then
    rm -rf -- "$RUNTIME"
    echo "Removed managed AURA runtime."
fi

if [[ -f "$AURA" && ! -L "$AURA" ]] && grep -q "AURA_MANAGED_LAUNCHER" "$AURA"; then
    rm -f -- "$AURA"
    echo "Removed AURA launcher."
fi

if [[ -f "$CTL" && ! -L "$CTL" ]] && grep -q "AURA_MANAGED_LAUNCHER" "$CTL"; then
    rm -f -- "$CTL"
    echo "Removed AURA controller."
fi

if [[ -f "$DESKTOP" && ! -L "$DESKTOP" ]] && grep -q "X-AURA-Managed=true" "$DESKTOP"; then
    rm -f -- "$DESKTOP"
    echo "Removed AURA desktop entry."
fi

if [[ -d "$FONTS" && ! -L "$FONTS" && -f "$FONTS/.aura-managed" ]]; then
    rm -rf -- "$FONTS"
    echo "Removed AURA-managed fonts."
fi

if [[ "${1:-}" == "--purge-cache" ]]; then
    if [[ -d "$XDG_CACHE_HOME/aura" && ! -L "$XDG_CACHE_HOME/aura" ]]; then
        rm -rf -- "$XDG_CACHE_HOME/aura"
        echo "Removed AURA cache."
    fi
fi

echo "AURA uninstall process finished. Backups and project source were preserved."
