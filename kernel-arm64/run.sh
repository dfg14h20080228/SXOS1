#!/bin/bash
# SXOS1 ARM64 原型启动脚本（在 x86 Linux 主机上用 QEMU 模拟 ARM64 真机环境）
# 骁龙 / 天玑 都是 ARMv8-A 64 位核心，所以这里用 -cpu cortex-a57（ARMv8-A）代表同一指令集
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
QEMU="${QEMU:-qemu-system-aarch64}"
export LD_LIBRARY_PATH="/home/user/localroot/root/usr/lib/x86_64-linux-gnu:/home/user/localroot/root/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH}"
export QEMU_MODULE_DIR="/home/user/localroot/root/usr/lib/x86_64-linux-gnu/qemu"
"$QEMU" -M virt -cpu cortex-a57 -m 512 \
  -L /home/user/localroot/root/usr/share/qemu \
  -kernel "$HERE/out/SXOS1-arm64.elf" \
  -device ramfb -display none -nic none -semihosting -monitor none
