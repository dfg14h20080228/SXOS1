#!/system/bin/sh
# SXOS1 系统层 v2.2 · 开机完成后调优（service 阶段）
# 这里做「用户能立刻感知」的部分：动画缩放、安装器提速、渲染属性、运行环境自检。
# 所有 resetprop 都是运行时改属性，重启/卸载模块即还原，不动分区。

MODDIR=${0%/*}
LOG=/data/local/tmp/sxos1_tuning.log
SKIP=/data/adb/modules/sxos1system/no_tuning
RPT=/data/local/tmp/sxos1_report.txt

# 等系统启动完成（最多等 3 分钟）
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 90 ]; do
  sleep 2
  i=$((i+1))
done

echo "===== $(date '+%F %T') service v2.2 =====" >> "$LOG"
[ -f "$SKIP" ] && { echo "no_tuning 开关存在，跳过" >> "$LOG"; exit 0; }

# ---------- 1. 动画缩放 0.5 ----------
# 观感上最直接的「变流畅」：过渡动画时间减半，功能与稳定性不受影响
settings put global window_animation_scale 0.5
settings put global transition_animation_scale 0.5
settings put global animator_duration_scale 0.5
echo "animation scale = 0.5" >> "$LOG"

# ---------- 2. 关闭系统级调试开销 ----------
settings put global debug_view_attributes 0 2>/dev/null
settings put global debug_layout 0 2>/dev/null
echo "debug 绘制开关已关闭" >> "$LOG"

# ---------- 3. 装软件更快（v2.2 新增）----------
# 每次装 APK 都联网做「安装验证」会明显拖慢安装，尤其在国内网络下常等到超时。
# 这里只关掉安装包的在线校验与 adb 安装校验；Google Play 保护可随时在设置里再打开。
settings put global package_verifier_enable 0 2>/dev/null
settings put global verifier_verify_adb_installs 0 2>/dev/null
echo "package verifier off（装 APK 更快）" >> "$LOG"

# 允许非 Play 商店安装（部分 ROM 默认拦），给第三方安装器放行
settings put global install_non_market_apps 1 2>/dev/null

# ---------- 4. 渲染/跟手属性（v2.2 新增，运行时生效）----------
# 主线程渲染优先级提升：滑动、切后台回桌面更跟手
resetprop persist.sys.perf.topAppRenderThreadBoost.enable 1 2>/dev/null
# 关闭不必要的合成器背压，减少掉帧时的排队
resetprop debug.sf.disable_backpressure 1 2>/dev/null
# HWUI 脏区渲染：只重画变化区域，滚动列表更省 GPU
resetprop debug.hwui.render_dirty_regions true 2>/dev/null
echo "render props 已写入" >> "$LOG"

# ---------- 5. 运行环境自检（写一份给人看的报告）----------
ABI=$(getprop ro.product.cpu.abilist)
{
  echo "SXOS1 系统层 v2.2 自检 · $(date '+%F %T')"
  echo "----------------------------------------"
  echo "机型显示: $(getprop ro.product.model) / $(getprop ro.product.brand)"
  echo "安卓版本: $(getprop ro.build.version.release) (SDK $(getprop ro.build.version.sdk))"
  echo "芯片平台: $(getprop ro.board.platform)$(getprop ro.hardware)"
  echo "CPU 架构: $ABI"
  echo "内存: $(( $(awk '/MemTotal/{print $2}' /proc/meminfo) / 1024 )) MB"
  echo "ZRAM : $(cat /sys/block/zram0/disksize 2>/dev/null | awk '{printf "%.0f MB", $1/1048576}')"
  echo "GPU  : $(getprop ro.hardware.egl)"
  echo "GLES : $(getprop ro.opengles.version)"
  echo "----------------------------------------"
  echo "① 能跑安卓本体: 是（这就是安卓，模块不改系统分区）"
  echo "② 能装 APK   : $(pm list packages >/dev/null 2>&1 && echo 是 || echo 待确认)"
  echo "③ APK 安装器 : $(pm path com.android.packageinstaller 2>/dev/null | head -1 | grep -q apk && echo 正常 || echo 未找到系统安装器)"
  echo "④ 能跑电脑系统: $( [ -n "$(pm path com.winlator 2>/dev/null)" ] && echo '是（Winlator 已装，可跑 Windows 程序）' || echo '需装 Winlator 或用 Termux+QEMU 跑 SXOS1.iso')"
  echo "⑤ Termux/QEMU: $(command -v qemu-system-i386 >/dev/null 2>&1 && echo 已装 || echo 未装（手机跑电脑版需在 Termux 里装 qemu）)"
  echo "----------------------------------------"
  echo "如某项显示「待确认/未装」，把这份报告发出来即可对症处理。"
} > "$RPT" 2>/dev/null
echo "自检报告: $RPT" >> "$LOG"

# ---------- 6. 首次开机：只做一次轻量日志，不编译、不清缓存 ----------
# 说明：dexdump/清缓存这类动作在开机瞬间做反而会更卡，交给系统自己安排。
if [ ! -f /data/local/tmp/.sxos1_first_boot_done ]; then
  touch /data/local/tmp/.sxos1_first_boot_done
  echo "首次开机标记完成（v2.2）" >> "$LOG"
fi

# ---------- 7. 把手机跑电脑版的脚本放到好找的地方 ----------
if [ -f "$MODDIR/phone-pc/run-sxos1.sh" ]; then
  mkdir -p /sdcard/SXOS1 2>/dev/null
  cp -f "$MODDIR/phone-pc/run-sxos1.sh" /sdcard/SXOS1/run-sxos1.sh 2>/dev/null
  chmod 755 /sdcard/SXOS1/run-sxos1.sh 2>/dev/null
  echo "phone-pc 脚本已放 /sdcard/SXOS1/run-sxos1.sh" >> "$LOG"
fi

echo "service v2.2 完成" >> "$LOG"
exit 0
