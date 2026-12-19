#!/usr/bin/env bash
# 在 Linux/macOS 上直接跑 SXOS1（需要先装 qemu：sudo apt install qemu-system-x86）
cd "$(dirname "$0")"
QEMU=${QEMU:-qemu-system-i386}
command -v "$QEMU" >/dev/null || { echo "没找到 qemu，先装：sudo apt install qemu-system-x86"; exit 1; }
"$QEMU" -cdrom out/SXOS1.iso -m 256 -vga std "$@"
