#!/bin/bash
# SXOS1 完整系统镜像 · 一键刷入（macOS / Linux）
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
IMG="$HERE/SXOS1-system-arm64.img"
XZ="$IMG.xz"

say(){ printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[SXOS1]\033[0m %s\n' "$*"; exit 1; }

command -v fastboot >/dev/null 2>&1 || die "没装 fastboot，先装 Android platform-tools"

# 1. 解压
if [ ! -f "$IMG" ]; then
  [ -f "$XZ" ] || die "找不到 $XZ"
  say "解压镜像（3 GB，几分钟）…"
  xz -dk -T0 "$XZ" || die "解压失败"
fi
say "镜像就绪：$(du -h "$IMG" | cut -f1)"

# 校验：包不完整就不刷（刷一半是最容易出砖的情况）
if [ -f "$XZ" ] && [ -f "$HERE/SHA256SUMS" ]; then
  say "校验镜像完整性…"
  ( cd "$HERE" && grep -F "$(basename "$XZ")" SHA256SUMS | sha256sum -c - ) || die "校验不通过：包损坏，重新下载"
fi

# 2. 等设备进 bootloader
say "手机进 fastboot：关机后按住 音量下+电源，或 adb reboot bootloader"
for i in $(seq 1 60); do
  if fastboot devices 2>/dev/null | grep -q .; then break; fi
  sleep 2
  [ $i -eq 60 ] && die "没检测到 fastboot 设备"
done
fastboot devices
say "已连接。注意：接下来会清空 data（加 --no-wipe 可跳过），10 秒内可 Ctrl+C 取消"; sleep 10

# 3. 关校验（有原厂 vbmeta 时才做）
if [ -f "$HERE/vbmeta.img" ]; then
  say "关闭 verity（用同目录 vbmeta.img）"
  fastboot --disable-verity --disable-verification flash vbmeta "$HERE/vbmeta.img" || \
    say "vbmeta 刷写失败，继续（部分机型不需要这步）"
else
  say "同目录没放 vbmeta.img，跳过关校验（多数机型可直接刷，报错再说）"
fi

# 4. 动态分区机型先删逻辑分区
say "尝试删除 product 逻辑分区（非动态分区机型会报错，忽略即可）"
fastboot delete-logical-partition product_a >/dev/null 2>&1
fastboot delete-logical-partition product_b >/dev/null 2>&1

# 5. 刷系统
say "刷入系统分区（3 GB，USB 2.0 大约 5~15 分钟，别拔线）"
fastboot flash system "$IMG" || die "刷写失败：检查分区名是否为 system、BL 是否解锁"

# 6. 清数据 + 重启
if [ "${1:-}" = "--no-wipe" ]; then
  say "按 --no-wipe 跳过清数据（跨版本升级可这样，首次刷不建议）"
else
  say "清空 data 并重启"
  fastboot -w || fastboot erase userdata
fi
fastboot reboot
say "完成。首次开机 3~8 分钟（要重新生成缓存），耐心等。"
