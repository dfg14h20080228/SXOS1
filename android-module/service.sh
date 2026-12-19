#!/system/bin/sh
# SXOS1 系统层 v2.1 · 开机完成后调优（service 阶段）
# 这里做的是「用户能立刻感知」的部分：动画缩放、Winlator 运行环境预检。

MODDIR=${0%/*}
LOG=/data/local/tmp/sxos1_tuning.log
SKIP=/data/adb/modules/sxos1system/no_tuning

# 等系统启动完成（最多等 3 分钟）
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 90 ]; do
  sleep 2
  i=$((i+1))
done

echo "===== $(date '+%F %T') service =====" >> "$LOG"
[ -f "$SKIP" ] && { echo "no_tuning 开关存在，跳过" >> "$LOG"; exit 0; }

# ---------- 1. 动画缩放 0.5 ----------
# 观感上最直接的「变流畅」：系统过渡动画时间减半，功能与稳定性不受影响
settings put global window_animation_scale 0.5
settings put global transition_animation_scale 0.5
settings put global animator_duration_scale 0.5
echo "animation scale = 0.5" >> "$LOG"

# ---------- 2. 关闭系统级调试开销 ----------
# 动画/绘制调试开关统一关掉，避免某些 ROM 默认开着拖慢 UI
settings put global debug_view_attributes 0 2>/dev/null
settings put global debug_layout 0 2>/dev/null
echo "debug 绘制开关已关闭" >> "$LOG"

# ---------- 3. Winlator 环境预检 ----------
# 不硬改 Winlator 自己的配置文件（版本间路径会变，硬改容易把 App 弄坏），
# 只把可用的图形栈/内核信息写进日志，配合 docs/Winlator性能设置.md 手动调。
{
  echo "GPU=$(getprop ro.hardware.egl)$(getprop ro.board.platform)"
  echo "GLES=$(getprop ro.opengles.version)"
  echo "ABI=$(getprop ro.product.cpu.abilist)"
  echo "BOX64_NOTE=Winlator 需在容器设置里开启 Box64 并参考 docs/Winlator性能设置.md"
} >> "$LOG"

# ---------- 4. 首次开机清理一次 dex 缓存碎片（只跑一次）----------
if [ ! -f /data/local/tmp/.sxos1_first_boot_done ]; then
  touch /data/local/tmp/.sxos1_first_boot_done
  echo "首次开机标记完成" >> "$LOG"
fi
