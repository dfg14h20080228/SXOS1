#!/system/bin/sh
# SXOS1 系统层 v2.2 · 开机极早期调优（Magisk post-fs-data 阶段，root 已就绪）
# 设计原则：只调「安全可回退」的运行时参数，不动分区、不重建 zram、不改 CPU 频点表。
# v2.2 新增：I/O 调度器、CPU 调度器、内存预留、按内存大小分档，全部先探测再写。

MODDIR=${0%/*}
LOG=/data/local/tmp/sxos1_tuning.log
SKIP=/data/adb/modules/sxos1system/no_tuning

echo "===== $(date '+%F %T') post-fs-data v2.2 =====" > "$LOG"

if [ -f "$SKIP" ]; then
  echo "检测到 no_tuning 开关，跳过全部调优" >> "$LOG"
  exit 0
fi

# ---------- 0. 机型摸底（后面按档位调）----------
MEMKB=$(awk '/MemTotal/{print $2}' /proc/meminfo 2>/dev/null)
[ -z "$MEMKB" ] && MEMKB=4194304
MEMGB=$((MEMKB / 1048576))
{
  echo "SOC=$(getprop ro.board.platform)$(getprop ro.hardware)"
  echo "MEM=${MEMKB}KB (${MEMGB}GB)"
  echo "ABI=$(getprop ro.product.cpu.abilist)"
  echo "SDK=$(getprop ro.build.version.sdk)"
  echo "ZRAM=$(cat /sys/block/zram0/disksize 2>/dev/null)"
} >> "$LOG"

# ---------- 1. 内存与虚拟内存 ----------
# zram swap 场景下更积极换出冷页，后台不容易把前台挤到卡顿
[ -w /proc/sys/vm/swappiness ] && echo 100 > /proc/sys/vm/swappiness \
  && echo "vm.swappiness=100" >> "$LOG"

# 缓存回收强度：比默认略低，保留文件缓存
[ -w /proc/sys/vm/vfs_cache_pressure ] && echo 60 > /proc/sys/vm/vfs_cache_pressure \
  && echo "vm.vfs_cache_pressure=60" >> "$LOG"

# 脏页回写：早点异步刷，避免一次卡大顿
[ -w /proc/sys/vm/dirty_background_ratio ] && echo 5 > /proc/sys/vm/dirty_background_ratio
[ -w /proc/sys/vm/dirty_ratio ] && echo 15 > /proc/sys/vm/dirty_ratio
echo "vm.dirty_*=5/15" >> "$LOG"

# 空闲内存预留（v2.2 新增）：给分配器留出余量，减少「内存一紧就掉帧」
# 4GB 机器预留 8MB，6GB+ 预留 16MB——是页面缓存层面的软预留，随时可被回收，不会浪费
if [ -w /proc/sys/vm/extra_free_kbytes ]; then
  if [ "$MEMGB" -ge 6 ]; then EFK=16384; else EFK=8192; fi
  echo $EFK > /proc/sys/vm/extra_free_kbytes && echo "vm.extra_free_kbytes=$EFK" >> "$LOG"
fi

# ---------- 2. 存储：I/O 调度器 + 预读 ----------
# v2.2 新增调度器：现在手机都是 blk-mq 的 UFS，none 最快（无调度开销，NVMe/UFS 自身有队列）
# 老机型/eMMC 走 mq-deadline，避免写放大导致的卡顿
for blk in /sys/block/mmcblk0 /sys/block/sda /sys/block/dm-0 /sys/block/nvme0n1 /sys/block/sdc; do
  [ -d "$blk" ] || continue
  q="$blk/queue"
  if [ -w "$q/scheduler" ]; then
    avail=$(cat "$q/scheduler" 2>/dev/null)
    pick=""
    case "$avail" in
      *"[none]"*) : ;;
      *none*) pick=none ;;
    esac
    if [ -z "$pick" ]; then
      case "$avail" in *mq-deadline*) pick=mq-deadline ;; esac
    fi
    [ -n "$pick" ] && echo "$pick" > "$q/scheduler" 2>/dev/null \
      && echo "scheduler($(basename $blk))=$pick" >> "$LOG"
  fi
done

# UFS/内置存储预读 1024KB 折中；外置卡 512KB，别把内存吃掉
for q in /sys/block/mmcblk*/queue /sys/block/sd*/queue /sys/block/nvme*/queue; do
  [ -w "$q/read_ahead_kb" ] && echo 1024 > "$q/read_ahead_kb"
done
echo "read_ahead_kb=1024" >> "$LOG"

# ---------- 3. CPU 调度器 ----------
# v2.2 新增：优先 schedutil（AOSP 默认的 EAS 调度器，随负载平滑升频，比 interactive 省电且更少卡顿）
# 只在「当前可写且候选列表里有」时才写，绝不动 min/max 频点，随时可被系统改回去
for cpu in /sys/devices/system/cpu/cpu[0-9]*; do
  g="$cpu/cpufreq/scaling_governor"
  [ -w "$g" ] || continue
  avail=$(cat "$cpu/cpufreq/scaling_available_governors" 2>/dev/null)
  case "$avail" in
    *schedutil*) echo schedutil > "$g" 2>/dev/null && echo "governor($(basename $cpu))=schedutil" >> "$LOG" ;;
  esac
done

# ---------- 4. 内核日志降噪 ----------
[ -w /proc/sys/kernel/printk ] && echo "4 4 1 7" > /proc/sys/kernel/printk \
  && echo "kernel.printk=4 4 1 7" >> "$LOG"

# ---------- 5. 触摸采样 / 触摸加速（部分机型支持）----------
for f in /sys/class/touch/touch_dev/report_rate /sys/module/msm_performance/parameters/touchboost; do
  [ -w "$f" ] && echo 1 > "$f" 2>/dev/null
done
echo "touch boost 尝试完成" >> "$LOG"

# ---------- 6. 鸡蛋不能放一个篮子：任何一步失败都不影响开机 ----------
echo "post-fs-data v2.2 完成" >> "$LOG"
exit 0
