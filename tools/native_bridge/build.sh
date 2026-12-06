#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${SCRIPT_DIR}/dual_mouse_bridge.c"
OUT_DIR="${SCRIPT_DIR}/../bin"
OUT_LINUX="${OUT_DIR}/dual_mouse_bridge_linux"

mkdir -p "${OUT_DIR}"

echo "Building Linux native dual-mouse bridge..."
gcc -O2 -Wall -Wextra "${SRC}" -o "${OUT_LINUX}"
chmod +x "${OUT_LINUX}"
echo "Built: ${OUT_LINUX}"
echo ""
echo "Windows (MinGW-w64) build command:"
echo "  gcc -O2 dual_mouse_bridge.c -o ../bin/dual_mouse_bridge_win64.exe -lws2_32 -luser32"
