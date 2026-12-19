#!/system/bin/sh
# SXOS1 一键体检 v3 —— 刷完后在手机上跑这个，就知道到底成没成
pass=0; fail=0; warn=0
ok(){ echo "✓ $1"; pass=$((pass+1)); }
no(){ echo "✗ $1"; fail=$((fail+1)); }
wn(){ echo "! $1"; warn=$((warn+1)); }

echo "===== SXOS1 体检 v6 ====="

# 0 先探一下包管理器活不活 —— pm 死掉时，后面"没装/组件缺"全是假情报
SYSID_OK=0
PM_OK=0
pm list packages >/dev/null 2>&1 && PM_OK=1
if [ "$PM_OK" = "0" ]; then
  wn "包管理器无响应：装 apk、组件、Winlator 这几项跳过（这份体检不完整，重启后再跑一次）"
fi

# 1 系统标识
ID=$(getprop ro.build.display.id)
case "$ID" in
  *SXOS1*) ok "系统标识：$ID"; SYSID_OK=1 ;;
  "") wn "读不到系统标识（不是安卓环境，或 adb 不稳定）" ;;
  *) no "系统标识：$ID（不是 SXOS1，镜像没刷进去）" ;;
esac

# 2 机型 / 版本 / 指令集
M=$(getprop ro.product.model); S=$(getprop ro.build.version.sdk); A=$(getprop ro.build.version.release)
ok "机型 / 安卓：$M · Android $A (SDK $S)"
ABI=$(getprop ro.product.cpu.abilist)
if [ -z "$ABI" ]; then wn "读不到指令集（属性为空）"
elif echo "$ABI" | grep -q arm64; then ok "指令集：$ABI"
else no "指令集不含 arm64：$ABI"; fi

# 3 Winlator 是否装上
if [ "$PM_OK" = "0" ]; then
  wn "Winlator 是否预装：查不了（包管理器无响应）"
elif pm list packages 2>/dev/null | grep -q com.winlator; then
  ok "Winlator 已安装"
  WOK=1
else
  no "Winlator 没装（预装失败，用助手 app 装一次即可）"
  WOK=0
fi

# 4 原生库（一开就崩基本都是这里缺）
N=$(ls /system/app/Winlator/lib/arm64/*.so 2>/dev/null | wc -l)
[ "$N" -ge 35 ] && ok "Winlator 原生库：$N 个" || no "Winlator 原生库：$N 个（应为 35）"
# 也看运行时装到 data 里的那份（系统应用会解压到 /data/app 或 /data/data）
ND=$(ls -d /data/app/*/com.winlator*/lib/arm64 2>/dev/null | head -1)
[ -n "$ND" ] && ok "运行库目录：$ND" || wn "运行库目录未解出（首次启动后才会有）"

# 5 投放目录
[ -d /sdcard/SXOS1/PCSoftware ] && ok "电脑软件投放目录：/sdcard/SXOS1/PCSoftware" || no "投放目录没建出来"
[ -f /sdcard/SXOS1/使用说明.txt ] && ok "说明书已放到 /sdcard/SXOS1/" || wn "说明书没拷过去"

# 6 Winlator 全盘访问（能不能读到你放的 exe，就看这条）
AO=$(appops get com.winlator MANAGE_EXTERNAL_STORAGE 2>/dev/null)
echo "$AO" | grep -q allow && ok "Winlator 全盘访问：已允许" || wn "Winlator 全盘访问：未允许（助手 app 里点一下授权）"

# 7 首次自愈有没有跑
[ -f /data/local/tmp/sxos1.firstboot.done ] && ok "首次配置已执行" || wn "首次配置未跑（可手动：sh /system/etc/sxos1/firstboot.sh）"

# 8 动画缩放
AS=$(settings get global window_animation_scale 2>/dev/null)
if [ -z "$AS" ]; then wn "动画缩放：读不到"
elif [ "$AS" = "0.5" ]; then ok "动画缩放：0.5x"
else wn "动画缩放：$AS（可手动设 0.5）"; fi

# 9 屏幕 / 空间
HZ=$(dumpsys display 2>/dev/null | grep -o "fps=[0-9.]*" | head -1 | cut -d= -f2)
[ -z "$HZ" ] && HZ=$(dumpsys SurfaceFlinger 2>/dev/null | grep -m1 -o "[0-9][0-9.]* fps" | cut -d' ' -f1)
[ -z "$HZ" ] && HZ=$(cat /sys/class/graphics/fb0/modes 2>/dev/null | grep -o "p[0-9]*$" | tr -d p | head -1)
[ -z "$HZ" ] && HZ=$(dumpsys display 2>/dev/null | grep -m1 -o "refreshRate=[0-9.]*" | cut -d= -f2)
[ -n "$HZ" ] && ok "屏幕刷新率：${HZ} Hz" || wn "刷新率读不到（不影响使用）"
FREE=$(df /data 2>/dev/null | tail -1 | awk '{print $4}')
case "$FREE" in ''|*[!0-9]*) FREE=$(df / 2>/dev/null | tail -1 | awk '{print $4}');; esac
[ -n "$FREE" ] && ok "可用空间：$((FREE/1024/1024)) GB" || wn "空间读不到"

# 10 三件套（能不能装 apk）
for p in com.android.packageinstaller com.google.android.packageinstaller com.android.documentsui com.android.settings; do
  [ "$PM_OK" = "0" ] && continue
  pm list packages 2>/dev/null | grep -q "$p" && ok "组件在：$p" || wn "组件缺：$p"
done


# 11 版本门槛：system 必须 ≥ vendor（差一级就是卡 logo）
VSDK=$(getprop ro.vendor.build.version.sdk)
if [ -n "$VSDK" ]; then
  if [ "$VSDK" -gt "$S" ] 2>/dev/null; then
    no "版本门槛：vendor SDK $VSDK > system SDK $S（会卡 logo）"
  else
    ok "版本门槛：vendor SDK $VSDK ≤ system SDK $S"
  fi
else
  wn "读不到 vendor SDK"
fi
# 12 Treble / 槽位 / 校验状态
T=$(getprop ro.treble.enabled); SL=$(getprop ro.boot.slot_suffix); VB=$(getprop ro.boot.verifiedbootstate)
ok "Treble：${T:-未知} ｜ 槽位：${SL:-无(A-only)} ｜ 校验状态：${VB:-未知}"
# 13 Winlator 是不是官方签名（列出签名摘要前 8 位，和官方包对比）
SIG=$(dumpsys package com.winlator 2>/dev/null | grep -m1 -o "signatures=\[[0-9a-f]*" | tr -d 'signatures=[ ')
[ -n "$SIG" ] && ok "Winlator 签名指纹：${SIG:0:16}…" || wn "读不到 Winlator 签名"
# 14 容器空间（Winlator 解压根系统要 ~2GB）
DF=$(df /data 2>/dev/null | tail -1 | awk '{print $4}')
case "$DF" in ''|*[!0-9]*) DF="";; esac
if [ -n "$DF" ] && [ "$DF" -lt 2097152 ] 2>/dev/null; then
  no "data 剩余不足 2GB，Winlator 解压根系统会失败"
else
  ok "data 空间够 Winlator 解压（≥2GB）"
fi


# 15 中文字体与一键修中文（Wine 没字体会全方块）
if [ -f /sdcard/SXOS1/Fonts/NotoSansSC-Regular.ttf ]; then
  FSZ=$(wc -c < /sdcard/SXOS1/Fonts/NotoSansSC-Regular.ttf 2>/dev/null | tr -d ' ')
  if [ "${FSZ:-0}" -gt 10000000 ] 2>/dev/null; then
    ok "中文字体在位（$((FSZ/1024/1024)) MB）"
  else
    no "中文字体不完整（${FSZ:-0} 字节，应 16 MB）"
  fi
else
  no "缺中文字体 —— 助手点「⑤ 修中文方块」，或双击 /sdcard/SXOS1/Fonts 里的 Fix-Chinese.bat"
fi
[ -f /sdcard/SXOS1/Fonts/Fix-Chinese.bat ] && ok "一键修中文脚本在位" || wn "缺 Fix-Chinese.bat"
[ -f /sdcard/SXOS1/Fonts/Test-Win.bat ] && ok "Windows 自检脚本在位" || wn "缺 Test-Win.bat"


# 16 系统模块（权限页、媒体库都在 apex 里，缺了会"设置闪退/相册空"）
for m in com.android.permission.capex com.android.mediaprovider.capex com.android.art.capex; do
  [ -f "/system/apex/$m" ] && ok "系统模块：$m" || no "缺系统模块：$m"
done
# 16.5 芯片平台（骁龙 / 天玑 判定，决定该套哪套参数）
PLAT=$(getprop ro.board.platform); HW=$(getprop ro.hardware); EGL=$(getprop ro.hardware.egl)
SOCS="$PLAT $HW $EGL"
case "$SOCS" in *mt[0-9]*|*MT[0-9]*|*mali*) SOC=mtk;; *) SOC=other;; esac
case "$SOCS" in *sm[0-9]*|*msm*|*kona*|*lahaina*|*kalama*|*crow*|*qcom*|*adreno*) SOC=qcom;; esac
case "$SOC" in
  mtk)  ok "芯片平台：天玑/MTK（$PLAT）→ 用 GLES 渲染，Vulkan 多为半残";;
  qcom) ok "芯片平台：骁龙（$PLAT）→ 保留 Adreno 默认 Vulkan 渲染";;
  *)    wn "芯片平台未识别（$PLAT / $HW），用通用参数";;
esac
RD=$(getprop debug.hwui.renderer)
[ -n "$RD" ] && ok "渲染器：$RD" || wn "渲染器用系统默认"
GLS=$(dumpsys SurfaceFlinger 2>/dev/null | grep -m1 -io "GLES: [A-Za-z0-9 ._-]*" | head -1)
[ -n "$GLS" ] && ok "GPU 后端：$GLS" || wn "读不到 GPU 后端（不影响装软件）"
case "$(getprop ro.hardware.egl)" in
  *swiftshader*) no "GPU 驱动没加载，退回软件渲染 —— 会非常卡（vendor 与 GSI 不匹配）";;
esac

# 17 助手自己的全盘访问（决定「⑤ 修中文方块」能不能直接用）
AO2=$(appops get com.sxos1.check MANAGE_EXTERNAL_STORAGE 2>/dev/null)
echo "$AO2" | grep -q allow && ok "SXOS1 助手 全盘访问：已允许" || wn "SXOS1 助手 全盘访问：未允许（可 adb shell appops set com.sxos1.check MANAGE_EXTERNAL_STORAGE allow）"

# 18 /sdcard 真能写吗（前面建了目录不代表能落盘）
if touch /sdcard/SXOS1/.w 2>/dev/null; then
  rm -f /sdcard/SXOS1/.w 2>/dev/null; ok "/sdcard 可写"
else
  no "/sdcard 不可写（存储没挂载 / 权限模型异常）"
fi

# 16.6 骁龙专项（Adreno 型号 / kgsl / SDK 严格对比）
KGPU=""
[ -f /sys/class/kgsl/kgsl-3d0/gpu_model ] && KGPU=$(cat /sys/class/kgsl/kgsl-3d0/gpu_model 2>/dev/null)
if [ -n "$KGPU" ]; then
  ok "Adreno 型号：$KGPU（kgsl 正常，硬件加速在）"
  case "$KGPU" in
    *[Aa]6[0-9][0-9]*|*[Aa]7[0-9][0-9]*)
      ok "Adreno 6xx/7xx 及以上 —— 可以直接用 Turnip 驱动跑 DXVK，Winlator 里选 Vulkan 更快" ;;
  esac
elif [ -d /sys/class/kgsl ]; then
  wn "有 kgsl 但没型号文件（驱动在，信息不全）"
else
  wn "没有 kgsl 节点（非骁龙平台，或 vendor 驱动没起来）"
fi
VSDK=$(getprop ro.vendor.build.version.sdk); SSDK=$(getprop ro.build.version.sdk)
if [ -n "$VSDK" ] && [ -n "$SSDK" ]; then
  if [ "$VSDK" = "$SSDK" ]; then ok "厂商层 SDK $VSDK = 系统 SDK $SSDK（严丝合缝，这是能起机的关键）"
  else no "厂商层 SDK $VSDK ≠ 系统 SDK $SSDK —— 刷完大概率卡第一屏，别硬刷"; fi
fi
for pr in debug.sf.latch_unsignaled debug.sf.enable_gl_backpressure; do
  P=$(getprop $pr); [ -n "$P" ] && ok "合成器参数 $pr=$P"
done

echo "-----"
echo "通过 $pass 项 / 警告 $warn 项 / 不通过 $fail 项"
if [ "$SYSID_OK" != "1" ]; then
  echo "结论：这不是 SXOS1 系统（标识「${ID:-读不到}」）—— 这份体检不作数，别当「就绪」用。"
  echo "      没刷进去 / 仍在原厂系统 / 槽位没切，三种可能，先确认刷的是哪个槽。"
elif [ "$fail" -eq 0 ]; then
  echo "结论：SXOS1 就绪。把 exe 丢进 /sdcard/SXOS1/PCSoftware，打开 Winlator 就能装。"
else
  echo "结论：$fail 项不通过，见上面 ✗ 行。"
fi
