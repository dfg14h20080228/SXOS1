#!/bin/bash
# ============================================================
# SXOS1 免刷机配置（macOS / Linux）
# 不刷机、不解锁 BL、不要 root —— 只用一根数据线，
# 把手机配成"能装 apk、能开电脑软件"的状态。
# 这就是 vivo / iQOO 这类不能解锁的机器的正路。
# ============================================================
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
APK="$HERE/Winlator-11.3.apk"
URL="https://github.com/dfg14h20080228/SXOS1/releases/latest/download/Winlator-11.3.apk"

say(){ printf '\033[1;36m[SXOS1]\033[0m %s\n' "$*"; }
ok(){  printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
no(){  printf '\033[1;33m  !\033[0m %s\n' "$*"; }
die(){ printf '\033[1;31m[SXOS1] %s\033[0m\n' "$*"; exit 1; }

command -v adb >/dev/null 2>&1 || die "没装 adb。装 Android platform-tools 后再跑（或把 platform-tools 加进 PATH）"

# ── 1. 找设备 ────────────────────────────────────────────
say "找手机…（先在手机上打开「开发者选项 → USB 调试」，插线后手机会弹授权，点『允许』）"
adb start-server >/dev/null 2>&1
UNAUTH_SAID=0
for i in $(seq 1 30); do
  adb devices 2>/dev/null | awk 'NR>1 && $2=="device"{f=1} END{exit !f}' && break
  if adb devices 2>/dev/null | awk 'NR>1 && $2=="unauthorized"{f=1} END{exit !f}'; then
    # 只提一次，别刷屏（原来会连刷 30 遍，把有用的信息顶掉）
    if [ "$UNAUTH_SAID" = "0" ]; then
      say "手机弹了「允许 USB 调试吗」→ 去手机屏幕点『允许』（勾「一律允许」）。我等你，不再刷屏。"
      UNAUTH_SAID=1
    fi
  fi
  sleep 2
  if [ "$i" -eq 30 ]; then
    die "60 秒没连上。三种常见原因：① 线只能充电（换数据线）② 电脑没装驱动 ③ 手机锁着屏（解锁再插）"
  fi
done
MODEL=$(adb shell getprop ro.product.model 2>/dev/null | tr -d '\r')
SDK=$(adb shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')
ABI=$(adb shell getprop ro.product.cpu.abilist 2>/dev/null | tr -d '\r')
ok "已连上：$MODEL · Android SDK $SDK · $ABI"
echo "$ABI" | grep -q arm64 || die "这台不是 arm64 手机，Winlator 跑不了"

# ── 2. 拿安装包 ──────────────────────────────────────────
if [ ! -f "$APK" ]; then
  say "本地没有 Winlator 安装包，自动下载（157 MB，断网就失败）…"
  curl -L --progress-bar -o "$APK" "$URL" || die "下载失败，可手动下载 $URL 放到本脚本同目录并改名 Winlator-11.3.apk"
fi
ok "安装包就绪：$(ls -l "$APK" | awk '{print int($5/1048576)" MB"}')"

# ── 3. 装 Winlator ───────────────────────────────────────
say "安装 Winlator（约 1~3 分钟，手机屏幕上别点取消）…"
if adb install -r -g "$APK" 2>&1 | tee /dev/stderr | grep -q "Success"; then
  ok "安装成功"
else
  no "普通安装失败，试一次覆盖重装…"
  adb uninstall com.winlator >/dev/null 2>&1
  adb install -r -g "$APK" || die "装不上：手机可能开了「纯净模式/应用加固」，去设置里关掉再跑一次"
  ok "安装成功"
fi

# ── 4. 建投放目录 + 说明书 ───────────────────────────────
say "建目录 /sdcard/SXOS1/PCSoftware，写投放规则…"
adb shell mkdir -p /sdcard/SXOS1/PCSoftware
printf '%s\n' \
 '把要装的 Windows 程序（exe / msi / 绿色版文件夹）放到这个目录里。' \
 '然后在手机里打开 Winlator → 新建容器 → 到 /storage/emulated/0/SXOS1/PCSoftware 双击运行。' \
 '详细步骤见 /sdcard/SXOS1/装电脑软件教程.txt' \
 | adb shell "cat > '/sdcard/SXOS1/PCSoftware/放这里.txt'" 2>/dev/null
ok "目录就绪"

# ── 4.5 中文字体（Wine 没字体 → 中文全是方块）───────────
say "准备中文字体（修中文方块用）…"
adb shell mkdir -p /sdcard/SXOS1/Fonts >/dev/null 2>&1
if [ -f "$HERE/NotoSansSC-Regular.ttf" ]; then
  adb push "$HERE/NotoSansSC-Regular.ttf" /sdcard/SXOS1/Fonts/NotoSansSC-Regular.ttf >/dev/null 2>&1
fi
if [ -f "$HERE/修中文.reg" ]; then
  adb push "$HERE/修中文.reg" "/sdcard/SXOS1/Fonts/修中文.reg" >/dev/null 2>&1
fi
if [ ! -f "$HERE/NotoSansSC-Regular.ttf" ]; then
  # 本地没有就从手机系统里拿（每台 Android 都有中文字体）
  adb shell 'cp /system/fonts/NotoSansCJK-Regular.ttc /sdcard/SXOS1/Fonts/NotoSansCJK-Regular.ttc' >/dev/null 2>&1
fi
CNT=$(adb shell ls /sdcard/SXOS1/Fonts 2>/dev/null | tr -d '\r' | grep -c .)
[ "${CNT:-0}" -gt 0 ] && ok "字体已放到 /sdcard/SXOS1/Fonts（$CNT 个文件）" \
  || no "字体没进去，可用助手 App 的「⑤ 修中文方块」补"


# ── 5. 关键一步：给 Winlator 全盘访问 ────────────────────
# MANAGE_EXTERNAL_STORAGE 是 appop，不是普通权限，必须这么写；
# 少了这一步，Winlator 里看不到你放的 exe。
say "授予全盘访问（这是能不能读到你 exe 的关键）…"
adb shell appops set com.winlator MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
for p in android.permission.READ_EXTERNAL_STORAGE android.permission.WRITE_EXTERNAL_STORAGE android.permission.POST_NOTIFICATIONS; do
  adb shell pm grant com.winlator "$p" >/dev/null 2>&1
done
AO=$(adb shell appops get com.winlator MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r')
case "$AO" in
  *allow*) ok "全盘访问：已允许" ;;
  *) no "全盘访问没写进去（部分机型限制）。手动开：设置→应用→Winlator→权限→文件和媒体→允许管理所有文件" ;;
esac

# ── 6. 允许装未知来源 apk + 动画 0.5 ─────────────────────
adb shell settings put global install_non_market_apps 1 >/dev/null 2>&1
adb shell settings put secure install_non_market_apps 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0.5 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0.5 >/dev/null 2>&1
adb shell settings put global animator_duration_scale 0.5 >/dev/null 2>&1
ok "系统设置已写（能不能装 apk / 动画更跟手）"

# ── 7. 打开 app ──────────────────────────────────────────
adb shell monkey -p com.winlator -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 \
  && ok "已在手机上打开 Winlator"

cat <<'EOF'

────────────────────────────────────────────
 配好了。接下来照这个点（5 分钟）：
 1) Winlator 右上「+」新建容器：
      Box64 预设 x86_64 ｜ Windows 10 ｜ 1280x720 ｜ 显存 512MB
      图形驱动：办公用 WineD3D，游戏用 Turnip + DXVK
 2) 创建（第一次解压 1~3 分钟，之后不用等；断网也能解）
 3) 进容器 → This PC → /storage/emulated/0/SXOS1/PCSoftware
 4) 双击 exe，正常安装即可
 排错看：/sdcard/SXOS1/装电脑软件教程.txt
────────────────────────────────────────────
EOF
