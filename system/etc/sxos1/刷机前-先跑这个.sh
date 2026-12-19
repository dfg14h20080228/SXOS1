#!/bin/bash
# ============================================================
# SXOS1 刷机前体检（macOS / Linux，手机正常开机、开 USB 调试）
# 回答一个问题：这台手机能不能刷 SXOS1？不能的话卡在哪一条？
# 只读，不改手机任何东西。
# ============================================================
set -u
say(){ printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
ok(){  printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
no(){  printf '\033[1;31m  ✗\033[0m %s\n' "$*"; }
wn(){  printf '\033[1;33m  !\033[0m %s\n' "$*"; }
g(){ adb shell getprop "$1" 2>/dev/null | tr -d '\r'; }

command -v adb >/dev/null 2>&1 || { echo "没装 adb"; exit 1; }
adb devices 2>/dev/null | awk 'NR>1 && $2=="device"{f=1} END{exit !f}' || {
  echo "没连上手机。开 USB 调试、插线、手机上点『允许』，再跑一次。"; exit 1; }

echo "════════ SXOS1 刷机前体检 ════════"
echo
MODEL=$(g ro.product.model); BRAND=$(g ro.product.brand); VENDOR=$(g ro.product.vendor.model)
SDK=$(g ro.build.version.sdk); VSDK=$(g ro.vendor.build.version.sdk)
ABI=$(g ro.product.cpu.abilist); TREBLE=$(g ro.treble.enabled)
PATCH=$(g ro.build.version.security_patch); BOOTLOADER=$(g ro.bootloader)
say "手机：$BRAND $MODEL（vendor 标识 $VENDOR）"
ok "系统版本：Android $(g ro.build.version.release)（SDK $SDK）/ vendor SDK ${VSDK:-未知}"
ok "指令集：$ABI"
ok "安全补丁：$PATCH"
echo

say "检查 1/4：架构"
case "$ABI" in
  *arm64*) ok "arm64 —— 符合" ;;
  *) no "不是 arm64，SXOS1 只支持 arm64 手机" ;;
esac

say "检查 2/4：能不能装 GSI（Treble）"
[ "${TREBLE:-}" = "true" ] && ok "Treble 支持：true" || no "Treble 未开启，装不了 GSI（这台不是 GSI 机型）"

say "检查 3/4：版本门槛（vendor 必须正好是 SDK 34）"
if [ "${VSDK:-0}" -gt 34 ] 2>/dev/null; then
  no "vendor 是 SDK $VSDK，比镜像（34）新 —— 刷了必然起不来"
elif [ "${VSDK:-0}" -lt 34 ] 2>/dev/null; then
  no "vendor 是 SDK $VSDK，比镜像（34）老 —— 骁龙机上这就是卡第一屏的头号原因"
  say "     两种解法：① 先升到官方 Android 14 再刷；② 告诉我，我给你出 SDK $VSDK 的定制包"
else
  ok "vendor SDK ${VSDK:-同 system}=34，正好对上"
fi

say "顺手看一眼芯片（决定后面刷法和参数）"
# 注意：这里必须走 adb 取，不能直接调 getprop —— getprop 是手机上的命令，电脑上没有
PLAT=$(g ro.board.platform)
if [ -z "$PLAT" ]; then
  wn "芯片读不到（ro.board.platform 为空），刷机脚本会再问你一次"
else
  case "$PLAT" in
    mt[0-9]*|MT[0-9]*) ok "芯片：联发科天玑（$PLAT）—— 刷机走 lk + 双 disable 路线" ;;
    sm[0-9]*|msm*|sdm*|kona*|lahaina*|kalama*|crow*|pineapple*|qcom*)
        ok "芯片：高通骁龙（$PLAT）—— 刷机走 fastbootd 路线" ;;
    exynos*) ok "芯片：三星 Exynos（$PLAT）—— 本包未针对性适配，谨慎" ;;
    *) wn "芯片：$PLAT（非常见代号），按通用流程走" ;;
  esac
fi

say "检查 4/4：能不能解锁 Bootloader（最常卡在这里）"
case "$(echo "$BRAND $MODEL" | tr 'A-Z' 'a-z')" in
  *vivo*|*iqoo*|*oppo*|*realme*|*一加*|*oneplus*)
    if echo "$(echo "$BRAND $MODEL" | tr 'A-Z' 'a-z')" | grep -Eq 'vivo|iqoo'; then
      no "vivo / iQOO 官方不提供 BL 解锁 —— 这台刷不了，走免刷机路线（免刷机配置.sh）"
    else
      wn "$BRAND 部分机型可申请解锁（要在官方渠道申请，有等待期），先确认你那台在名单里"
    fi
    ;;
  *xiaomi*|*redmi*|*poco*|*小米*|*红米*)
    ok "小米/Redmi/POCO：可以解锁（小米社区申请解锁权限，需登录+等待 7 天）"
    ;;
  *google*|*pixel*)
    ok "Pixel：可以解锁（设置→系统→开发者选项→OEM 解锁）"
    ;;
  *motorola*|*moto*)
    ok "摩托罗拉：可以解锁（官网申请解锁码）"
    ;;
  *)
    wn "品牌 $BRAND 不在已知名单里，去官方论坛查『解锁 BL』那一项"
    ;;
esac

echo
echo "════════ 结论 ════════"
case "$(echo "$BRAND $MODEL" | tr 'A-Z' 'a-z')" in
  *vivo*|*iqoo*)
    echo "这台刷不了（厂商不给解锁）。用【免刷机配置.sh】：一根线就能装 Winlator、"
    echo "建目录、给全盘访问，一样能开电脑软件。" ;;
  *) echo "按上面 4 条看：全绿就能刷 SXOS1-system-arm64.img.xz；
有 ✗ 就先解决那一条，别硬刷。" ;;
esac
echo
echo "镜像要求：system 分区 ≥ 2.4 GB（SXOS1 r13 解压 2.29 GB）"
