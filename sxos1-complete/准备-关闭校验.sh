#!/bin/bash
# SXOS1 · 刷机前准备：在原厂系统里关掉 verity / 校验
# 为什么必须先做这一步：我们的 system 镜像是改过的，AVB 校验和不匹配，
# 不关校验的手机开机会直接拒绝引导（卡 logo / 跳 recovery，也就是俗称的“变砖”）。
set -u
say(){ printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[SXOS1] %s\033[0m\n' "$*"; exit 1; }

command -v adb >/dev/null 2>&1 || die "没装 adb，先装 Android platform-tools"

say "1) 手机开机、连电脑、打开「USB 调试」，等设备授权…"
# adb wait-for-device 没设备时会一直卡着（macOS 也没有 timeout 命令），
# 改成自己数秒，卡住 60 秒就明确告诉你卡在哪一步
WAITED=0
while [ "$WAITED" -lt 30 ]; do
  if adb devices 2>/dev/null | awk 'NR>1 && $2=="device"{f=1} END{exit !f}'; then break; fi
  if adb devices 2>/dev/null | awk 'NR>1 && $2=="unauthorized"{f=1} END{exit !f}'; then
    [ "$WAITED" = "0" ] && say "   手机屏幕上有「允许 USB 调试」→ 点允许（勾一律允许）"
  fi
  WAITED=$((WAITED+1)); sleep 2
done
if ! adb devices 2>/dev/null | awk 'NR>1 && $2=="device"{f=1} END{exit !f}'; then
  die "60 秒没等到可用设备。查：数据线（能充电不等于能传数据）/ 驱动 / 手机是否锁屏 / USB 调试是否开着"
fi
adb devices
MODEL=$(adb shell getprop ro.product.model 2>/dev/null | tr -d '\r')
BUILD=$(adb shell getprop ro.build.display.id 2>/dev/null | tr -d '\r')
say "   当前系统：$MODEL / $BUILD"
say "   （这两行先记下，刷坏了要回原厂就靠它找固件）"

say "2) 尝试 adb root（需要原厂已 root 或装了 Magisk）"
if ! adb root 2>&1 | grep -qi "restarting\|already running as root"; then
  say "   adb root 不可用 —— 走 Plan B："
  cat <<'B'
   Plan B（三条任选其一）：
     a. 装 Magisk 拿到 root 后再跑本脚本
     b. 用 TWRP 进 recovery，Advanced → 关 verity（Disable verity / DM-Verity）
     c. 找到本机原厂 vbmeta.img，和镜像放同一目录，刷机脚本会自动
        --disable-verity --disable-verification flash vbmeta vbmeta.img
B
  exit 2
fi
adb wait-for-device

say "3) 关闭 verity / 校验（会改 vbmeta，不影响数据）"
adb disable-verity 2>&1 | tail -3

say "4) 重启进 bootloader"
adb reboot bootloader
sleep 6
fastboot devices
say "完成。现在跑 flash-sxos1.sh（或双击 刷SXOS1-完整系统.bat）刷镜像。"
