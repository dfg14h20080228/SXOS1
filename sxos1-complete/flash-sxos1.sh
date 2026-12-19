#!/bin/bash
# SXOS1 完整系统镜像 · 一键刷入（macOS / Linux）
# 设计原则：能提前发现的问题，绝不留到刷到一半才炸。
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
IMG="$HERE/SXOS1-system-arm64.img"
XZ="$IMG.xz"
NO_WIPE=0
SLOT_ALL=0
for a in "$@"; do
  case "$a" in
    --no-wipe)  NO_WIPE=1;;
    --slot=all) SLOT_ALL=1;;
    -h|--help)  echo "用法: $0 [--no-wipe] [--slot=all]"; exit 0;;
    *) echo "未知参数：$a（可用：--no-wipe / --slot=all）"; exit 1;;
  esac
done

# getvar 精确取值：键里带冒号（partition-size:system）时，awk 按 ': *' 切会切碎，必须按整行剥
gv(){
  fastboot getvar "$1" 2>&1 | sed -n "s/^$1: *//p" | head -1 | tr -d '\r'
}
say(){ printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
ok(){  printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[SXOS1] %s\033[0m\n' "$*"; exit 1; }

command -v fastboot >/dev/null 2>&1 || die "没装 fastboot，先装 Android platform-tools"

# ── 1. 解压 ──────────────────────────────────────────────
if [ ! -f "$IMG" ]; then
  [ -f "$XZ" ] || die "找不到 $XZ（或已解压的 $IMG）"
  say "校验压缩包…（不通过说明下载残缺，别刷）"
  xz -t "$XZ" || die "压缩包损坏，重新下载"
  say "解压镜像（解压后 2.6 GB，几分钟）…"
  xz -dk -T0 "$XZ" || die "解压失败（磁盘空间够吗？要 3 GB 以上）"
fi

# ── 2. 三重自检：哈希 / 体积 / ext4 头 ───────────────────
if [ -f "$XZ" ] && [ -f "$HERE/SHA256SUMS" ]; then
  say "校验 SHA256…"
  ( cd "$HERE" && grep -F "$(basename "$XZ")" SHA256SUMS | sha256sum -c - ) || die "哈希不符：包坏了，重新下载"
  ok "哈希一致"
fi

SIZE=$(wc -c < "$IMG")
[ "$SIZE" -gt 1000000000 ] || die "镜像只有 $SIZE 字节，明显不完整"
# ext4 超级块魔数 0x53EF 在偏移 1080；读不到就不是 ext4，刷进去必砖
MAGIC=$(dd if="$IMG" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
[ "$MAGIC" = "53ef" ] || die "镜像不是合法 ext4（魔数 $MAGIC），文件下坏了"
ok "镜像完整：$((SIZE/1024/1024)) MB，ext4 头正常"

# ── 3. 等设备 ────────────────────────────────────────────
say "手机进 fastboot：关机后按住 音量下+电源；或 adb reboot bootloader"
for i in $(seq 1 60); do
  fastboot devices 2>/dev/null | grep -q . && break
  sleep 2
  [ "$i" -eq 60 ] && die "60 秒没检测到 fastboot 设备（驱动 / 数据线 / 是否已解锁？）"
done
fastboot devices
DEV_MODEL=$(gv product)
DEV_BOOT=$(gv version-bootloader)
[ -n "${DEV_MODEL:-}" ] && say "识别到机型：$DEV_MODEL（bootloader $DEV_BOOT）" || say "读不到机型（部分机型不支持），继续"
SLOT=$(gv current-slot)
[ -n "${SLOT:-}" ] && say "当前槽位：$SLOT" || say "机型无 A/B 槽位（单系统分区）"


# ── 3.5 芯片平台：骁龙 和 天玑 刷法不一样，先判清楚 ─────
# 骁龙(sm/msm/qcom)：system 在 super 里 → 必须在 fastbootd 里刷
# 天玑(mt/MTK)：lk 对 vbmeta 的校验更死，且必须先关 verity，否则必卡 logo
SOC=""
PLATFORM=""
# 优先从已开机设备取（更准），取不到就按机型代号猜
PLATFORM=$(adb shell getprop ro.board.platform 2>/dev/null | tr -d '\r\n')
case "$PLATFORM" in
  mt[0-9]*|MT[0-9]*)   SOC="mtk";;
  sm[0-9]*|msm*|sdm*|kona*|lahaina*|kalama*|crow*|pineapple*) SOC="qcom";;
esac
if [ -z "$SOC" ]; then
  case "$(printf '%s' "${DEV_MODEL:-}${DEV_BOOT:-}" | tr 'A-Z' 'a-z')" in
    *mt*|*k6*|*k8*) SOC="mtk";;
    *sm*|*msm*|*qcom*|*adreno*) SOC="qcom";;
  esac
fi
if [ -z "$SOC" ]; then
  printf '\033[1;33m[SXOS1] 判不出是骁龙还是天玑。选一下：1) 骁龙  2) 天玑  3) 不确定（按通用走）\033[0m\n'
  printf '选择 [1/2/3]: '; read -r PICK
  case "$PICK" in 1) SOC=qcom;; 2) SOC=mtk;; *) SOC="";; esac
fi
case "$SOC" in
  qcom) say "芯片：高通骁龙${PLATFORM:+（$PLATFORM）} —— 走 fastbootd 路线";;
  mtk)  say "芯片：联发科天玑${PLATFORM:+（$PLATFORM）} —— 走 lk+关verity 路线";;
  *)    say "芯片：未判定，按通用流程走（出错就看下面提示）";;
esac

# ── 4. 解锁状态 ──────────────────────────────────────────
UNLOCKED=$(gv unlocked)
[ "${UNLOCKED:-}" = "no" ] && die "Bootloader 没解锁。先开「OEM 解锁」，再 fastboot flashing unlock（会清数据）"

say "接下来会清空 data（加 --no-wipe 可跳过），10 秒内可 Ctrl+C"
[ "$NO_WIPE" -eq 0 ] && sleep 10

# ── 4.5 骁龙专属：system 是否在 super 里（是就必须进 fastbootd）──
if [ "$SOC" = "qcom" ]; then
  LOGICAL=$(gv is-logical:system)
  if [ "${LOGICAL:-}" = "yes" ]; then
    say "system 是逻辑分区 → 正在切到 fastbootd 模式"
    fastboot reboot fastboot 2>/dev/null || true
    sleep 8
    for i in $(seq 1 20); do
      fastboot devices 2>/dev/null | grep -q . && break; sleep 2
    done
    say "已进入 fastbootd（屏幕会显示 FASTBOOTD）"
  fi
fi

# ── 5. 关校验：这一步不做，改过的系统镜像大概率起不来 ────
# 原理：SXOS1 的 system 是重新打包的，没有 AVB 签名链；
# 设备那边会校验失败 → 卡开机第一屏。必须把 vbmeta 的校验关掉，
# 而 vbmeta 是「每台机器各自的原厂文件」，不能通用，所以只能你自己放。
if [ -f "$HERE/vbmeta.img" ]; then
  say "关闭 verity / verification（用同目录 vbmeta.img）"
  fastboot --disable-verity --disable-verification flash vbmeta "$HERE/vbmeta.img" \
    || die "vbmeta 刷写失败。检查：BL 是否解锁、vbmeta.img 是否这台机器的原厂包"
  ok "校验已关闭"
else
  printf '\033[1;33m[SXOS1] 缺少 vbmeta.img —— 这一步不做，刷完可能卡在第一屏\033[0m\n'
  cat <<'TIP'
  怎么拿到你自己机器的 vbmeta.img：
    1) 下你这台机型的「原厂固件包」（官网/售后渠道的线刷包）
    2) 包里找 vbmeta.img（小米：images/vbmeta.img；Pixel：原厂 factory 包里的 vbmeta.img）
    3) 把它放到本脚本同一个文件夹，重跑
  天玑 A/B 机型（有 vbmeta_system 分区的）如果刷完仍卡 logo：
     fastboot --disable-verity --disable-verification flash vbmeta_system vbmeta_system.img
     （vbmeta_system.img 同样要你机器原厂的）

  不刷 vbmeta 也能试：有些机器 BL 解锁后默认已关闭校验，直接刷就能起；
  起了就不用管，卡第一屏就是缺这一步。
TIP
  say "10 秒内按 Ctrl+C 中止；继续则跳过 vbmeta"
  sleep 10
fi

# ── 6. 先腾空间，再判断装不装得下 ────────────────────────
say "尝试删除 product 逻辑分区腾空间（非动态分区机型报错可忽略）"
fastboot delete-logical-partition product_a >/dev/null 2>&1
fastboot delete-logical-partition product_b >/dev/null 2>&1

# 注意：fastboot 的 partition-size 单位是「字节」，有的机型还返回 0x 十六进制。
# 之前当 KB 算，等于把 2.6 GB 读成 260 万 MB —— 判断永远"够大"，扩容逻辑从来不会触发。
parse_bytes(){
  case "${1:-}" in
    0x*|0X*) printf '%d' "${1#0[xX]}" 2>/dev/null || echo 0;;
    ''|*[!0-9]*) echo 0;;
    *) echo "$1";;
  esac
}
PSIZE_BYTES=$(parse_bytes "$(gv partition-size:system)")
if [ "${PSIZE_BYTES:-0}" -gt 0 ] 2>/dev/null; then
  PSIZE_MB=$((PSIZE_BYTES / 1048576)); IMG_MB=$((SIZE / 1048576))
  say "system 分区 $PSIZE_MB MB / 镜像 $IMG_MB MB"
  if [ "$IMG_MB" -gt "$PSIZE_MB" ]; then
    MISS=$((IMG_MB - PSIZE_MB))
    say "分区比镜像小 $MISS MB，先试骁龙动态分区扩容（删掉 product 后 super 常有余量）"
    SYSNAME="system"; [ -n "${SLOT:-}" ] && SYSNAME="system_$SLOT"
    fastboot resize-logical-partition "$SYSNAME" $((SIZE)) >/dev/null 2>&1 \
      || fastboot resize-logical-partition "$SYSNAME" $((SIZE / 1024)) >/dev/null 2>&1 || true
    sleep 2
    PSIZE2_MB=$(( $(parse_bytes "$(gv partition-size:system)") / 1048576 ))
    if [ "${PSIZE2_MB:-0}" -ge "$IMG_MB" ] 2>/dev/null; then
      ok "扩容成功：system 现在 ${PSIZE2_MB} MB，够装"
    else
      die "装不下且扩不动：镜像比分区大 $MISS MB。这机器只能走轻量版模块（Magisk 装，不占 system 分区）"
    fi
  else
    ok "分区够大，余量 $((PSIZE_MB - IMG_MB)) MB"
  fi
else
  say "读不到分区大小（部分机型不支持），直接刷"
fi

# ── 7. 刷 ────────────────────────────────────────────────
say "刷入系统分区（${IMG_MB:-0} MB，USB2 大约 5~15 分钟，中途别拔线、别锁屏）"
if [ "$SLOT_ALL" = "1" ]; then
  say "按 --slot=all 双槽都刷（A/B 机型）"
  fastboot flash --slot=all system "$IMG" || die "刷写失败（--slot=all）：确认支持双槽"
else
  SYSNAME="system"; [ -n "${SLOT:-}" ] && SYSNAME="system_$SLOT"
  say "写入目标分区：$SYSNAME"
  fastboot flash "$SYSNAME" "$IMG" || fastboot flash system "$IMG" \
    || die "刷写失败：确认分区名是 system、BL 已解锁、数据线接触良好"
fi
[ -n "$(gv has-slot:system)" ] && say "分区支持 A/B 槽位：$(gv has-slot:system)"

# ── 8. 清数据重启 ────────────────────────────────────────
if [ "$NO_WIPE" -eq 1 ]; then
  say "按 --no-wipe 跳过清数据（首次刷强烈建议清）"
else
  say "清空 data 并重启"
  fastboot -w || fastboot erase userdata
fi
# 清 metadata 分区：换系统后旧的加密/元数据会让开机卡 logo，这一步很多人漏
fastboot erase metadata >/dev/null 2>&1 && say "已清 metadata"

fastboot reboot
say "已重启。首次开机 3~8 分钟（重建缓存，会黑屏/转圈，别断电）。"

# ── 9. 开机后自动体检（不用你再敲命令）──────────────────
say "等手机开机并连上 adb（最多 8 分钟）…"
BOOTED=0
for i in $(seq 1 96); do
  if command -v adb >/dev/null 2>&1 && adb devices 2>/dev/null | grep -qw device; then BOOTED=1; break; fi
  sleep 5
done
if [ "$BOOTED" = "1" ]; then
  sleep 20
  ID=$(adb shell getprop ro.build.display.id 2>/dev/null | tr -d '\r')
  SDK=$(adb shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')
  echo
  if echo "$ID" | grep -q SXOS1; then
    ok "刷机成功：$ID（SDK $SDK）"
  else
    say "当前系统标识是「$ID」—— 说明还在原厂系统上（可能 A/B 槽位没切，或刷的是另一个槽）"
  fi
  say "跑一次完整体检："
  adb shell sh /system/etc/sxos1/check.sh 2>/dev/null || \
    say "（check.sh 跑不起来，说明镜像没进去；把上面的输出发我）"
  echo
  say "体检结论在最后一行。全绿就可以用了："
  say "  装 apk → 文件管理器点开即可"
  say "  开电脑软件 → Winlator → + → x86_64/Win10/1280x720/512MB → 到 /sdcard/SXOS1/PCSoftware 双击 exe"
  say "  教程在手机里：/sdcard/SXOS1/装电脑软件教程.txt"
else
  say "没等到 adb（可能没开 USB 调试，或还在开机）。开机后手动跑："
  say "  adb shell sh /system/etc/sxos1/check.sh"
fi
printf '\033[1;36m[SXOS1]\033[0m 哪一步报错，把那几行输出发我。\n'
