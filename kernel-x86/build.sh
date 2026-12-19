#!/usr/bin/env bash
# 一键编译 SXOS1 -> out/SXOS1.iso（无需 root，工具链在 /home/user/localroot）
set -e
cd "$(dirname "$0")"
export PATH=/home/user/localroot/root/usr/bin:$PATH
export LD_LIBRARY_PATH=/home/user/localroot/root/usr/lib/x86_64-linux-gnu:/home/user/localroot/root/lib/x86_64-linux-gnu
GRUBLIB=/home/user/localroot/root/usr/lib/grub/i386-pc

echo "[1/4] 预渲染中文字模 -> src/glyphs.h"
python3 tools/genfont.py

echo "[2/4] 编译内核"
mkdir -p out
object_cmd=$(command -v objcopy)
$object_cmd -I binary -O elf32-i386 -B i386 assets/dragon.rgba out/dragon.o
nasm -f elf32 src/boot.asm -o out/boot.o
gcc -m32 -ffreestanding -fno-pic -fno-stack-protector -fno-asynchronous-unwind-tables \
    -mno-sse -mno-mmx -O2 -Wall -c src/kernel.c -o out/kernel.o
ld -m elf_i386 -T src/link.ld -o out/SXOS1.elf out/boot.o out/kernel.o out/dragon.o

echo "[3/4] 做 GRUB 光盘镜像"
rm -f out/iso/boot/phoneos.elf
mkdir -p out/iso/boot/grub
cp out/SXOS1.elf out/iso/boot/
cp iso/boot/grub/grub.cfg out/iso/boot/grub/
grub-mkimage -O i386-pc -d "$GRUBLIB" -o out/core.img -p /boot/grub \
  biosdisk iso9660 part_msdos multiboot normal all_video vbe video_bochs video_cirrus configfile echo test
cat "$GRUBLIB/cdboot.img" out/core.img > out/iso/boot/eltorito.img
rm -f out/SXOS1.iso
xorriso -as mkisofs -b boot/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table \
  -o out/SXOS1.iso out/iso >/dev/null 2>&1

echo "[4/4] 完成"
ls -lh out/SXOS1.iso out/SXOS1.elf
