@echo off
REM 在 Windows 上跑 SXOS1：先装 QEMU（https://qemu.weilnetz.de/w64/ 下载安装包）
REM 装完把下面路径改成你的 qemu-system-i386.exe 位置
set QEMU=C:\Program Files\qemu\qemu-system-i386.exe
"%QEMU%" -cdrom out\phoneos.iso -m 256 -vga std
pause
