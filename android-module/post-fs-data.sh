#!/system/bin/sh
# SXOS1 系统层 v2.1 · 开机极早期调优（Magisk post-fs-data 阶段，root 已就绪）
# 设计原则：只调「安全可回退」的运行时参数，不动分区、不改 zram 大小、不动 CPU 频点。

MODDIR=${0%/*}
LOG=/data/local/tmp/sxos1_tuning.log
SKIP=/data/adb/modules/sxos1system/no_tuning

echo "===== $(date '+%F %T') post-fs-data =====" > "$LOG"

if [ -f "$SKIP" ]; then
  echo "检测到 no_tuning 开关，跳过全部调优" >> "$LOG"
  exit 0
fi

# ---------- 1. 内存与虚拟内存 ----------
# zram swap 场景下更积极换出冷页，后台不容易把前台挤到卡顿
for p in /proc/sys/vm/swappiness; do
  [ -w "$p" ] && echo 100 > "$p" && echo "vm.swappiness=100" >> "$LOG"
done
# 缓存回收强度：比默认略低，保留文件缓存
[ -w /proc/sys/vm/vfs_cache_pressure ] && echo 60 > /proc/sys/vm/vfs_cache_pressure \
  && echo "vm.vfs_cache_pressure=60" >> "$LOG"
# 脏页回写：早点异步刷，避免一次卡大顿
[ -w /proc/sys/vm/dirty_background_ratio ] && echo 5 > /proc/sys/vm/dirty_background_ratio
[ -w /proc/sys/vm/dirty_ratio ] && echo 15 > /proc/sys/vm/dirty_ratio
echo "vm.dirty_*=5/15" >> "$LOG"

# ---------- 2. 存储预读 ----------
# UFS/eMMC 顺序读（装 App、开 Winlator 镜像）更顺；过大会抢内存，1024KB 是折中值
for q in /sys/block/mmcblk*/queue /sys/block/sd*/queue /sys/block/dm-*/queue /sys/block/nvme*/queue; do
  [ -w "$q/read_ahead_kb" ] && echo 1024 > "$q/read_ahead_kb"
done
echo "read_ahead_kb=1024" >> "$LOG"

# ---------- 3. 内核日志降噪 ----------
# 只留警告以上，减少串口/内核环形缓冲的持续写入
[ -w /proc/sys/kernel/printk ] && echo "4 4 1 7" > /proc/sys/kernel/printk \
  && echo "kernel.printk=4 4 1 7" >> "$LOG"

# ---------- 4. 触摸采样（部分机型支持）----------
for f in /sys/class/touch/touch_dev/report_rate /sys/module/msm_performance/parameters/touchboost; do
  [ -w "$f" ] && echo 1 > "$f" 2>/dev/null
done
echo "touch boost 尝试完成" >> "$LOG"

# ---------- 5. 记录机型，方便排查 ----------
{
  echo "SOC=$(getprop ro.board.platform)$(getprop ro.hardware)"
  echo "MEM=$(grep MemTotal /proc/meminfo | awk '{print $2}') KB"
  echo "ZRAM=$(cat /sys/block/zram0/disksize 2>/dev/null)"
} >> "$LOG"
