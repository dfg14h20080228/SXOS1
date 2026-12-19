#!/data/data/com.termux/files/usr/bin/bash
# SXOS1 · 手机跑电脑系统（Termux + QEMU，不需要 root、不需要刷机）
# 用法（Termux 里）：
#   bash run-sxos1.sh            # 默认 512MB 内存、窗口显示
#   bash run-sxos1.sh 768        # 指定内存 MB（内存小的手机别超过 768）
#   bash run-sxos1.sh 512 vnc    # 用 VNC 显示（没有图形环境/SDL 起不来时）
# 说明：手机上没 KVM，走 QEMU 纯软件模拟，速度比电脑慢；SXOS1 内核空闲会 hlt 休眠，所以不会把手机烤热。
# 想退出：在 QEMU 窗口按 Ctrl+C，或关掉 Termux 通知栏里的会话。

set -u
MEM="${1:-512}"
MODE="${2:-sdl}"
DIR="$HOME/SXOS1"
ISO="$DIR/SXOS1.iso"
ISO_URL="https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1.iso"

say() { printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[SXOS1]\033[0m %s\n' "$*"; exit 1; }

# ---------- 1. 环境检查 ----------
[ -n "${PREFIX:-}" ] || die "请在 Termux 里运行（PREFIX 为空，说明不是 Termux）"
command -v pkg >/dev/null 2>&1 || die "找不到 pkg，Termux 安装不完整，重装 Termux 再来"

# QEMU 只装一次
if ! command -v qemu-system-i386 >/dev/null 2>&1 && ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
  say "第一次运行，正在装 QEMU（约 40 MB，几分钟）…"
  pkg update -y >/dev/null 2>&1
  pkg install -y qemu-system-x86-64 >/dev/null 2>&1 || pkg install -y qemu-system-x86_64 >/dev/null 2>&1 \
    || die "QEMU 装不上，先手动执行：pkg install qemu-system-x86-64"
fi

# ---------- 2. 拿镜像 ----------
mkdir -p "$DIR"
if [ ! -s "$ISO" ]; then
  say "下载 SXOS1.iso（1.5 MB）…"
  if command -v curl >/dev/null 2>&1; then
    curl -L --retry 3 -o "$ISO.part" "$ISO_URL" || die "下载失败，检查网络/DNS"
  else
    pkg install -y curl >/dev/null 2>&1
    curl -L --retry 3 -o "$ISO.part" "$ISO_URL" || die "下载失败"
  fi
  mv -f "$ISO.part" "$ISO"
fi
# 完整性：我们的 ISO 一定是 1 MB 以上
SZ=$(stat -c %s "$ISO" 2>/dev/null || echo 0)
[ "$SZ" -gt 1000000 ] || die "镜像不完整（$SZ 字节），删掉 $ISO 重跑"

# ---------- 3. 起虚拟机 ----------
QEMU=$(command -v qemu-system-i386 || command -v qemu-system-x86_64)
say "内存 ${MEM} MB · 显示 ${MODE} · $(basename "$QEMU")"
say "SXOS1 正在启动… 首次进桌面约 20~60 秒（取决于手机性能）"

COMMON="-M pc -cdrom $ISO -m $MEM -rtc base=localtime -no-reboot -name SXOS1"
case "$MODE" in
  vnc)
    say "VNC 已开在 127.0.0.1:5901，用 VNC Viewer 连 localhost:5901（密码无）"
    exec "$QEMU" $COMMON -vga std -display vnc=127.0.0.1:1
    ;;
  *)
    # SDL 走 Termux:X11 或 Termux 自带 sdl；没有就自动降级到 VNC
    if "$QEMU" $COMMON -vga std -display sdl -serial none 2>"$DIR/qemu.err"; then
      exit 0
    fi
    say "SDL 起不来（$(tail -1 "$DIR/qemu.err" 2>/dev/null)），自动改用 VNC…"
    exec "$QEMU" $COMMON -vga std -display vnc=127.0.0.1:1
    ;;
esac
