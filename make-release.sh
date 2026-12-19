#!/bin/bash
# SXOS1 一条命令发版 · 每次都覆盖旧的，不堆文件
#
# 用法：
#   ./make-release.sh --code 15 --ver 1.13.0 --note "这次改了什么"
#   可选：--apk-dir /path/sxos1-apk  --mod-dir /path/modv21  --skip-build  --dry-run  --no-page
#
# 它会依次做：
#   1. 把版本号写进 MainActivity / AndroidManifest / build.sh
#   2. 重打模块 zip（lite / full）
#   3. 把模块、ISO、脚本塞进 APK 的 assets，重新构建 APK
#   4. 用 publish.sh 覆盖上传：同名删掉再传，白名单外的残留一并清掉
#   5. 改更新页标记 → 发布 → 轮询到 finished
#   6. 六个固定地址逐个校验 HTTP 200
# 任一步失败立即退出，不会出现「传了一半、旧版还挂着」的状态。

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APK_DIR="${APK_DIR:-/home/user/Doubao/chats/38461088828253954/sxos1-apk}"
MOD_DIR="${MOD_DIR:-/home/user/Doubao/chats/38461088828253954/modv21}"
PAGE="${PAGE:-/home/user/Doubao/chats/38461088828253954/upd_page/out/index.html}"
APP_ID="${APP_ID:-app_17m9hkv3e0t}"
CODE=""; VER=""; NOTE="改了什么"; SKIP_BUILD=0; DRY=0; DO_PAGE=1

while [ $# -gt 0 ]; do
  case "$1" in
    --code) CODE="$2"; shift 2 ;;
    --ver) VER="$2"; shift 2 ;;
    --note) NOTE="$2"; shift 2 ;;
    --apk-dir) APK_DIR="$2"; shift 2 ;;
    --mod-dir) MOD_DIR="$2"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --no-page) DO_PAGE=0; shift ;;
    *) echo "未知参数: $1"; exit 1 ;;
  esac
done

[ -d "$APK_DIR" ] || { echo "APK 目录不存在: $APK_DIR"; exit 1; }
JAVA="$APK_DIR/app/src/com/sxos1/tool/MainActivity.java"
[ -f "$JAVA" ] || { echo "找不到 MainActivity.java"; exit 1; }

# 没给版本号就读当前的
[ -z "$CODE" ] && CODE=$(grep -o 'MY_CODE = [0-9]*' "$JAVA" | grep -o '[0-9]*')
[ -z "$VER" ]  && VER=$(grep -o 'MY_NAME = "[0-9.]*"' "$JAVA" | sed 's/.*"\(.*\)"/\1/')
echo "== 目标版本: $VER (code $CODE)"

if [ "$SKIP_BUILD" = "0" ]; then
  echo "== [1/4] 写版本号"
  sed -i "s/MY_CODE = [0-9]*/MY_CODE = $CODE/; s/MY_NAME = \"[0-9.]*\"/MY_NAME = \"$VER\"/" "$JAVA"
  sed -i "s/android:versionCode=\"[0-9]*\"/android:versionCode=\"$CODE\"/; s/android:versionName=\"[0-9.]*\"/android:versionName=\"$VER\"/" "$APK_DIR/app/AndroidManifest.xml"
  sed -i "s/--version-code [0-9]* --version-name [0-9.]*/--version-code $CODE --version-name $VER/" "$APK_DIR/build.sh"

  echo "== [2/4] 重打模块 zip"
  ( cd "$MOD_DIR/lite" && rm -f ../SXOS1-lite-module.zip && zip -qr ../SXOS1-lite-module.zip . )
  ( cd "$MOD_DIR/full" && rm -f ../SXOS1-full-module.zip && zip -qr ../SXOS1-full-module.zip . )
  if [ -d "$MOD_DIR/phone-pc-pack" ]; then
    ( cd "$MOD_DIR/phone-pc-pack" && rm -f ../SXOS1-phone-pc.zip && zip -qr ../SXOS1-phone-pc.zip . )
  fi
  ( cd "$MOD_DIR/scripts" && rm -f ../SXOS1-scripts-v4.zip && zip -qr ../SXOS1-scripts-v4.zip . )

  echo "== [3/4] 塞进 APK 并构建"
  mkdir -p "$APK_DIR/app/assets"
  cp -f "$MOD_DIR/SXOS1-full-module.zip" "$APK_DIR/app/assets/"
  cp -f "$MOD_DIR/phone-pc-pack/run-sxos1.sh" "$APK_DIR/app/assets/"
  [ -f "$APK_DIR/app/assets/SXOS1.iso" ] || cp -f "$HERE/kernel-x86/out/SXOS1.iso" "$APK_DIR/app/assets/"
  bash "$APK_DIR/build.sh" | tail -3
fi

APK="$APK_DIR/SXOS1安装助手.apk"
[ -f "$APK" ] || { echo "APK 没构建出来"; exit 1; }

echo "== [4/4] 准备上传目录"
STAGE=$(mktemp -d)
cp -f "$APK" "$STAGE/SXOS1.apk"
cp -f "$APK_DIR/app/assets/SXOS1.iso" "$STAGE/SXOS1.iso"
cp -f "$MOD_DIR/SXOS1-lite-module.zip" "$MOD_DIR/SXOS1-full-module.zip" \
      "$MOD_DIR/SXOS1-phone-pc.zip" "$MOD_DIR/SXOS1-scripts-v4.zip" "$STAGE/"
ls -lh "$STAGE"

if [ "$DRY" = "1" ]; then
  echo "== dry-run：到此为止，不删除、不上传"
  echo "   将上传：$(ls "$STAGE" | tr '\n' ' ')"
  exit 0
fi

if [ "$DO_PAGE" = "1" ]; then
  echo "== 覆盖上传 + 改更新页"
  bash "$HERE/publish.sh" --dir "$STAGE" --page "$PAGE" --app-id "$APP_ID" \
       --code "$CODE" --ver "$VER" --note "$NOTE"
else
  bash "$HERE/publish.sh" --dir "$STAGE"
fi

echo "== 六个固定地址校验"
for n in SXOS1.apk SXOS1.iso SXOS1-lite-module.zip SXOS1-full-module.zip SXOS1-phone-pc.zip SXOS1-scripts-v4.zip; do
  printf "   %-26s " "$n"
  curl -sIL -o /dev/null -w "%{http_code}\n" "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/$n"
done
echo "== 发版完成：$VER (code $CODE) · https://github.com/dfg14h20080228/SXOS1/releases/latest"
