#!/system/bin/sh
# SXOS1 一键体检 v3 —— 刷完后在手机上跑这个，就知道到底成没成
pass=0; fail=0; warn=0
ok(){ echo "✓ $1"; pass=$((pass+1)); }
no(){ echo "✗ $1"; fail=$((fail+1)); }
wn(){ echo "! $1"; warn=$((warn+1)); }

echo "===== SXOS1 体检 v3 ====="

# 1 系统标识
ID=$(getprop ro.build.display.id)
case "$ID" in
  *SXOS1*) ok "系统标识：$ID" ;;
  *) no "系统标识：$ID（不是 SXOS1，镜像没刷进去）" ;;
esac

# 2 机型 / 版本 / 指令集
M=$(getprop ro.product.model); S=$(getprop ro.build.version.sdk); A=$(getprop ro.build.version.release)
ok "机型 / 安卓：$M · Android $A (SDK $S)"
ABI=$(getprop ro.product.cpu.abilist)
echo "$ABI" | grep -q arm64 && ok "指令集：$ABI" || no "指令集不含 arm64：$ABI"

# 3 Winlator 是否装上
if pm list packages 2>/dev/null | grep -q com.winlator; then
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
[ "$AS" = "0.5" ] && ok "动画缩放：0.5x" || wn "动画缩放：$AS（可手动设 0.5）"

# 9 屏幕 / 空间
HZ=$(dumpsys display 2>/dev/null | grep -o "fps=[0-9.]*" | head -1 | cut -d= -f2)
[ -n "$HZ" ] && ok "屏幕刷新率：${HZ} Hz" || wn "刷新率读不到"
FREE=$(df /data 2>/dev/null | tail -1 | awk '{print $4}')
[ -n "$FREE" ] && ok "可用空间：$((FREE/1024/1024)) GB" || wn "空间读不到"

# 10 三件套（能不能装 apk）
for p in com.android.packageinstaller com.google.android.packageinstaller com.android.documentsui com.android.settings; do
  pm list packages 2>/dev/null | grep -q "$p" && ok "组件在：$p" || wn "组件缺：$p"
done

echo "-----"
echo "通过 $pass 项 / 警告 $warn 项 / 不通过 $fail 项"
if [ "$fail" -eq 0 ]; then
  echo "结论：SXOS1 就绪。把 exe 丢进 /sdcard/SXOS1/PCSoftware，打开 Winlator 就能装。"
else
  echo "结论：$fail 项不通过，见上面 ✗ 行。"
fi
