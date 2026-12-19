#!/bin/bash
# ============================================================
# SXOS1 镜像验证器 —— 你自己就能跑，不需要刷机、不需要手机
# 用法：  ./验证镜像.sh SXOS1-system-arm64.img.xz
# 作用：  把包从里到外拆一遍，确认「刷进去该有的东西都在、权限标签都对」。
#         任何一条 ✗ 就别刷，先发给我。
# ============================================================
set -u
F="${1:-SXOS1-system-arm64.img.xz}"
P=0; BAD=0
ok(){ printf '\033[1;32m  ✓\033[0m %s\n' "$*"; P=$((P+1)); }
no(){ printf '\033[1;31m  ✗\033[0m %s\n' "$*"; BAD=$((BAD+1)); }
h(){  printf '\n\033[1;36m── %s\033[0m\n' "$*"; }
need(){ command -v "$1" >/dev/null 2>&1 || { echo "缺命令：$1"; exit 1; }; }
need xz; need debugfs; need e2fsck

[ -f "$F" ] || { echo "找不到 $F"; exit 1; }

h "1. 压缩包本身"
xz -t "$F" 2>/dev/null && ok "xz 完整性通过" || no "xz 包损坏"
SZ=$(wc -c < "$F"); ok "体积 $SZ 字节（$(awk -v s=$SZ 'BEGIN{printf "%.0f", s/1048576}') MB）"
if [ -f SHA256SUMS ]; then
  if sha256sum -c SHA256SUMS --status 2>/dev/null; then ok "SHA256 与官方一致"; else no "SHA256 不符（下载残缺或被改过）"; fi
else
  echo "    （同目录没有 SHA256SUMS，跳过哈希对比）"
fi

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
h "2. 解压（约 2.2 GB，几分钟）"
xz -dc "$F" > "$TMP/i.img" || { no "解压失败"; exit 1; }
ok "解压完成：$(stat -c%s "$TMP/i.img" 2>/dev/null || stat -f%z "$TMP/i.img") 字节"

h "3. 文件系统"
M=$(dd if="$TMP/i.img" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
[ "$M" = "53ef" ] && ok "ext4 魔数正确（53ef）" || no "不是 ext4（$M）—— 刷进去必砖"
e2fsck -fn "$TMP/i.img" >/dev/null 2>&1 && ok "e2fsck 检查干净（无损坏、无未修复错误）" || no "e2fsck 报错，文件系统有问题"
FREE=$(dumpe2fs -h "$TMP/i.img" 2>/dev/null | awk -F: '/^Free blocks/{gsub(/ /,"",$2);print $2}')
[ "${FREE:-0}" -gt 10000 ] && ok "空闲块 $FREE（留了余量，不会满盘）" || no "空闲块只有 ${FREE:-0}，太满"

h "4. 系统标识"
BP=$(debugfs -R "cat /system/build.prop" "$TMP/i.img" 2>/dev/null)
echo "$BP" | grep -q "display.id=SXOS1" && ok "系统标识：$(echo "$BP" | grep display.id | cut -d= -f2)" || no "系统标识不是 SXOS1"
echo "$BP" | grep -q "version.sdk=34" && ok "SDK 34（Android 14）" || no "SDK 不是 34"
DUP=$(echo "$BP" | grep -E '^[a-z]' | cut -d= -f1 | sort | uniq -d | wc -l)
[ "$DUP" -eq 0 ] && ok "build.prop 无重复键（$(echo "$BP" | grep -cE '^[a-z]') 条）" || no "build.prop 有 $DUP 个重复键"

h "5. Winlator 与原生库"
WSZ=$(debugfs -R "stat /system/app/Winlator/Winlator.apk" "$TMP/i.img" 2>/dev/null | sed -n 's/.*Size: *\([0-9][0-9]*\).*/\1/p' | head -1)
[ "${WSZ:-0}" -gt 100000000 ] && ok "Winlator.apk 在位（$WSZ 字节）" || no "Winlator.apk 缺失或不全（${WSZ:-0} 字节，应 157,728,899）"
N=$(debugfs -R "ls /system/app/Winlator/lib/arm64" "$TMP/i.img" 2>/dev/null | tr -s ' ' '\n' | grep -c '\.so$')
[ "$N" -ge 35 ] && ok "原生库 $N 个（少一个就一点就崩）" || no "原生库只有 $N 个（应 ≥35）"

h "6. 开机自愈 / 说明书 / 自检 / 字体"
for f in /system/etc/init/sxos1.rc /system/etc/sxos1/firstboot.sh /system/etc/sxos1/check.sh \
         /system/etc/sxos1/readme.txt /system/etc/sxos1/装电脑软件教程.txt /system/etc/sxos1/SXOS1.iso \
         /system/etc/sxos1/Fonts/NotoSansSC-Regular.ttf /system/etc/sxos1/Fonts/Fix-Chinese.bat \
         /system/etc/sxos1/Fonts/FixChinese.reg /system/etc/sxos1/Fonts/Test-Win.bat; do
  debugfs -R "stat $f" "$TMP/i.img" 2>/dev/null | grep -q "Size:" && ok "在位：$f" || no "缺失：$f"
done
debugfs -R "stat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "system_file" \
  && ok "SELinux 标签 system_file（没标签系统读不到）" || no "firstboot.sh 缺 SELinux 标签"


h "6.5 系统模块与必备组件（缺了装机就没法装 apk / 权限页会崩）"
for m in com.android.permission.capex com.android.mediaprovider.capex com.android.art.capex; do
  debugfs -R "stat /system/apex/$m" "$TMP/i.img" 2>/dev/null | grep -q "Inode:" \
    && ok "模块在：$m" || no "缺模块：$m"
done
for a in /system/system_ext/priv-app/Settings /system/system_ext/priv-app/SystemUI \
         /system/system_ext/priv-app/Launcher3QuickStep /system/priv-app/PackageInstaller \
         /system/priv-app/DocumentsUI; do
  debugfs -R "stat $a" "$TMP/i.img" 2>/dev/null | grep -q "Inode:" && ok "组件在：${a##*/}" || no "缺组件：$a"
done
for b in /system/bin/pm /system/bin/appops /system/bin/settings /system/bin/sh; do
  debugfs -R "stat $b" "$TMP/i.img" 2>/dev/null | grep -q "Inode:" && ok "命令在：$b" || no "缺命令：$b"
done

h "7. 助手 App"
A=$(debugfs -R "stat /system/app/SXOS1Check/SXOS1Check.apk" "$TMP/i.img" 2>/dev/null | sed -n 's/.*Size: *\([0-9][0-9]*\).*/\1/p' | head -1)
[ "${A:-0}" -gt 10000 ] && ok "SXOS1 助手在位（$A 字节）" || no "助手 App 不在"


h "6.6 脚本能不能在安卓上真跑（这几条是 r17 修掉的坑）"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "wc -c < /sdcard" \
  && ok "体检脚本取文件大小用 wc -c（不再用 ls -l 第4列，那是组名）" \
  || no "体检脚本还在按 ls -l 列号取大小，会误报字体缺失"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "wait_sdcard" \
  && ok "开机脚本有 /sdcard 就绪重试（boot_completed 时存储可能还没挂）" \
  || no "开机脚本没重试，个别机型首次开机投放目录会建不出来"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "com.sxos1.check MANAGE_EXTERNAL_STORAGE" \
  && ok "开机脚本给助手自己开了全盘访问（修中文要写 /sdcard）" \
  || no "助手没全盘访问，点「修中文方块」会失败"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "sdcard 可写" \
  && ok "体检里带 /sdcard 实写测试" \
  || no "体检没有写盘测试，目录建了也可能写不进去"


h "6.7 骁龙 / 天玑 适配（r18 新增）"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "ro.board.platform" \
  && ok "开机脚本会读芯片代号（ro.board.platform）" || no "没做芯片识别"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "debug.hwui.renderer skiagl" \
  && ok "天玑走 GLES 渲染（Mali 的 Vulkan 多为半残）" || no "天玑没做渲染器适配"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "SXOS1/SOC.txt" \
  && ok "会输出平台报告 /sdcard/SXOS1/SOC.txt" || no "没有平台报告"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "芯片平台" \
  && ok "体检里报芯片平台与 GPU 后端" || no "体检不报平台"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "软件渲染" \
  && ok "GPU 掉到软件渲染会红字报警（卡顿的根因）" || no "没有软件渲染告警"


h "6.8 骁龙专项（r19 新增）"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "debug.sf.latch_unsignaled" \
  && ok "骁龙合成器开关 latch_unsignaled（减少掉帧）" || no "没给骁龙开合成器优化"
debugfs -R "cat /system/etc/sxos1/firstboot.sh" "$TMP/i.img" 2>/dev/null | grep -q "kgsl-3d0/gpu_model" \
  && ok "会读 Adreno 型号（kgsl 节点，骁龙独有）" || no "不读 Adreno 型号"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "厂商层 SDK" \
  && ok "体检会严格比对 vendor SDK 与系统 SDK（不等就红字拦）" || no "没有 SDK 严格比对"
debugfs -R "cat /system/etc/sxos1/check.sh" "$TMP/i.img" 2>/dev/null | grep -q "Adreno 型号" \
  && ok "体检会报 Adreno 型号并提示 Turnip" || no "体检不报 Adreno"


h "6.9 Windows 端与助手版本（r23 新增）"
debugfs -R "cat /system/etc/sxos1/刷SXOS1-完整系统.bat" "$TMP/i.img" 2>/dev/null | grep -q $'\r' \
  && ok "刷机 .bat 是 CRLF 行尾（LF 会让 cmd 找不到标签）" || no "刷机 .bat 还是 LF 行尾，Windows 上 goto 会失效"
debugfs -R "cat /system/etc/sxos1/刷SXOS1-完整系统.bat" "$TMP/i.img" 2>/dev/null | grep -q "tokens=3 delims=:" \
  && ok "分区大小按第 3 段取（partition-size:system: 值）" || no "分区大小取值段错了"
debugfs -R "cat /system/etc/sxos1/刷SXOS1-完整系统.bat" "$TMP/i.img" 2>/dev/null | grep -q "is-logical:system" \
  && ok ".bat 也会判逻辑分区并切 fastbootd" || no ".bat 不切 fastbootd（骁龙会失败）"
debugfs -R "dump /system/app/SXOS1Check/SXOS1Check.apk $TMP/ck.apk" "$TMP/i.img" 2>/dev/null
if [ -f "$TMP/ck.apk" ]; then
  VC=$( (aapt2 dump badging "$TMP/ck.apk" 2>/dev/null || aapt dump badging "$TMP/ck.apk" 2>/dev/null) | sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" | head -1)
  [ "${VC:-0}" -ge 5 ] && ok "镜像内助手版本 versionCode=$VC（含 ⑤ 修中文方块）" || no "镜像内助手只有 versionCode=${VC:-?}，缺 ⑤ 修中文方块"
else
  no "镜像里没能取出助手 apk"
fi

echo
echo "════════ 结论：通过 $P 项，不通过 $BAD 项 ════════"
[ "$BAD" -eq 0 ] && echo "这个包是完整的，可以刷。" || echo "有 $BAD 项没过，别刷，把上面 ✗ 的行发我。"
