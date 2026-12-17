#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

echo "=== [1/4] Building and running C++ DSP unit tests ==="
make -C "${REPO_ROOT}" test

echo ""
echo "=== [2/4] Running Python helper unit tests ==="
python3 "${REPO_ROOT}/tests/test_helper.py"

echo ""
echo "=== [3/4] Running qmllint structural checks ==="
lint_out="$(/usr/lib/qt6/bin/qmllint \
    -I /usr/lib/qt6/qml \
    -I "${REPO_ROOT}/quickshell" \
    "${REPO_ROOT}/quickshell/Components"/*.qml \
    "${REPO_ROOT}/quickshell/Windows"/*.qml 2>&1 || true)"

bad_lines="$(printf '%s\n' "${lint_out}" | grep -E "Error:|layout-positioning|property-override" || true)"
if [[ -n "${bad_lines}" ]]; then
    echo "${bad_lines}" >&2
    exit 1
fi
echo "qmllint component & window layout/property checks passed."

echo ""
echo "=== [4/4] Verifying Quickshell configuration load (offscreen) ==="
tmp_rt="$(mktemp -d)"
trap 'rm -rf "${tmp_rt}"' EXIT

qs_log="$(XDG_RUNTIME_DIR="${tmp_rt}" QT_QPA_PLATFORM=offscreen WAYLAND_DISPLAY= \
    timeout 3 quickshell --no-color -p "${REPO_ROOT}/quickshell/shell.qml" 2>&1 || true)"

if ! printf '%s\n' "${qs_log}" | grep -q "Configuration Loaded"; then
    echo "Quickshell failed to load AURA configuration:" >&2
    printf '%s\n' "${qs_log}" >&2
    exit 1
fi
echo "Quickshell loaded AURA configuration cleanly."
echo ""
echo "ALL TESTS PASSED."
