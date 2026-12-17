#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ARCHIVE="https://github.com/gameDev-vanshuu/Aura-music/archive/refs/heads/main.tar.gz"

for cmd in curl tar mktemp; do
    command -v "$cmd" >/dev/null 2>&1 || {
        echo "AURA installer: missing required command: $cmd" >&2
        exit 1
    }
done

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf -- "$TMP_DIR"
}
trap cleanup EXIT

echo "==> Downloading AURA..."
curl -fsSL "$REPO_ARCHIVE" -o "$TMP_DIR/aura.tar.gz"

echo "==> Extracting AURA..."
tar -xzf "$TMP_DIR/aura.tar.gz" --strip-components=1 -C "$TMP_DIR"

[[ -f "$TMP_DIR/scripts/install.sh" ]] || {
    echo "AURA installer: archive does not contain scripts/install.sh." >&2
    exit 1
}

echo "==> Starting local installer..."
bash "$TMP_DIR/scripts/install.sh"
