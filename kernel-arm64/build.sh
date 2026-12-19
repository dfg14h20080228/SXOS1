#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
export PATH=/home/user/localroot/root/usr/bin:$PATH
export LD_LIBRARY_PATH=/home/user/localroot/root/usr/lib/x86_64-linux-gnu:/home/user/localroot/root/lib/x86_64-linux-gnu
CC=aarch64-linux-gnu-gcc
mkdir -p out
aarch64-linux-gnu-objcopy -I binary -O elf64-littleaarch64 -B aarch64 assets/dragon.rgba out/dragon.o
$CC -c -march=armv8-a -ffreestanding -nostdlib -fno-pic -fno-stack-protector -O2 -Wall src/start.S -o out/start.o
$CC -c -march=armv8-a -ffreestanding -nostdlib -fno-pic -fno-stack-protector -fno-asynchronous-unwind-tables \
    -O2 -Wall -Isrc src/main.c -o out/main.o
aarch64-linux-gnu-ld -T src/link.ld -o out/SXOS1-arm64.elf out/start.o out/main.o out/dragon.o
aarch64-linux-gnu-objcopy -O binary out/SXOS1-arm64.elf out/SXOS1-arm64.bin
ls -lh out/SXOS1-arm64.elf
