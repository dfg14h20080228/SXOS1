#!/system/bin/sh
# SXOS1 首次开机自愈脚本（只跑一次，由 sxos1.rc 在 boot_completed 触发）
# 目的：让"刷完就能装 apk、就能开电脑软件"这件事不用你手动点任何设置。
MARK=/data/local/tmp/sxos1.firstboot.done
[ -f "$MARK" ] && { echo "已执行过，跳过"; exit 0; }

log() { echo "[SXOS1] $*"; }

# boot_completed 那一刻外部存储（FUSE）有时还没挂好，等它，最多 30 秒
wait_sdcard() {
  i=0
  while [ $i -lt 15 ]; do
    if [ -d /sdcard ] && touch /sdcard/.sxos1w 2>/dev/null; then
      rm -f /sdcard/.sxos1w 2>/dev/null
      return 0
    fi
    i=$((i+1)); sleep 2
  done
  return 1
}

# 包管理器要能应答，否则 pm/appops 全是空响应
wait_pm() {
  i=0
  while [ $i -lt 15 ]; do
    pm list packages >/dev/null 2>&1 && return 0
    i=$((i+1)); sleep 2
  done
  return 1
}

wait_sdcard || log "警告：/sdcard 30 秒还没就绪，继续尝试写入"
wait_pm || log "警告：包管理器无响应，权限授予可能失败"

# 1) 投放目录（用户能直接看到的那个）
mkdir -p /sdcard/SXOS1/PCSoftware 2>/dev/null
[ -f /sdcard/SXOS1/使用说明.txt ] || cp /system/etc/sxos1/readme.txt /sdcard/SXOS1/使用说明.txt 2>/dev/null
[ -f /sdcard/SXOS1/PCSoftware/放这里.txt ] || cp /system/etc/sxos1/PCSoftware-放这里.txt /sdcard/SXOS1/PCSoftware/放这里.txt 2>/dev/null
cp /system/etc/sxos1/check.sh /sdcard/SXOS1/自检.sh 2>/dev/null
cp /system/etc/sxos1/装电脑软件教程.txt /sdcard/SXOS1/装电脑软件教程.txt 2>/dev/null
chmod 0755 /sdcard/SXOS1/自检.sh 2>/dev/null
if [ -d /sdcard/SXOS1/PCSoftware ]; then
  log "投放目录 /sdcard/SXOS1/PCSoftware 就绪"
else
  log "失败：/sdcard/SXOS1/PCSoftware 没建出来"
fi

# 1.5) 中文字体 + 一键修中文（Wine 里没字体，中文全是方块）
mkdir -p /sdcard/SXOS1/Fonts 2>/dev/null
for f in NotoSansSC-Regular.ttf FixChinese.reg 修中文.reg Fix-Chinese.bat Test-Win.bat; do
  [ -f "/sdcard/SXOS1/Fonts/$f" ] || cp "/system/etc/sxos1/Fonts/$f" "/sdcard/SXOS1/Fonts/$f" 2>/dev/null
done
if [ -f /sdcard/SXOS1/Fonts/NotoSansSC-Regular.ttf ]; then
  log "Fonts/ 已就绪（双击 Fix-Chinese.bat 修中文方块）"
else
  log "失败：字体没拷到 /sdcard/SXOS1/Fonts"
fi

# 2) Winlator 全盘访问（这是它能不能读到你 exe 的关键，默认权限不够）
if pm list packages 2>/dev/null | grep -q com.winlator; then
  appops set com.winlator MANAGE_EXTERNAL_STORAGE allow 2>/dev/null
  pm grant com.winlator android.permission.READ_EXTERNAL_STORAGE 2>/dev/null
  pm grant com.winlator android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null
  pm grant com.winlator android.permission.POST_NOTIFICATIONS 2>/dev/null
  log "Winlator 全盘访问已授予"
else
  log "警告：没找到 com.winlator，预装可能失败"
fi

# 2.5) 给 SXOS1 助手自己授权 —— 这样"⑤ 修中文方块"不用你进设置页也能用
if pm list packages 2>/dev/null | grep -q com.sxos1.check; then
  appops set com.sxos1.check MANAGE_EXTERNAL_STORAGE allow 2>/dev/null
  pm grant com.sxos1.check android.permission.READ_EXTERNAL_STORAGE 2>/dev/null
  pm grant com.sxos1.check android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null
  pm grant com.sxos1.check android.permission.POST_NOTIFICATIONS 2>/dev/null
  log "SXOS1 助手 已获全盘访问"
fi

# 3) 允许装未知来源 apk（文件管理器点开就能装）
settings put global install_non_market_apps 1 2>/dev/null
settings put secure install_non_market_apps 1 2>/dev/null
# 4) 动画 0.5x，滑动更跟手（build.prop 管不到这里）
settings put global window_animation_scale 0.5 2>/dev/null
settings put global transition_animation_scale 0.5 2>/dev/null
settings put global animator_duration_scale 0.5 2>/dev/null
log "系统设置已写入"

# 5) 芯片平台适配：骁龙 / 天玑 走不同参数（r18 新增）
PLAT=$(getprop ro.board.platform)
HW=$(getprop ro.hardware)
EGL=$(getprop ro.hardware.egl)
GPUV=$(getprop ro.hardware.vulkan)
SOC="other"; SOCNAME="未知平台"
case "$PLAT $HW $EGL" in
  *mt[0-9]*|*MT[0-9]*|*mtk*|*mali*)  SOC="mtk";  SOCNAME="联发科 天玑/Helio";;
esac
case "$PLAT $HW $EGL" in
  *sm[0-9]*|*msm*|*kona*|*lahaina*|*kalama*|*crow*|*pineapple*|*qcom*|*adreno*) SOC="qcom"; SOCNAME="高通 骁龙";;
esac
case "$PLAT $HW $EGL" in
  *exynos*) SOC="exynos"; SOCNAME="三星 Exynos";;
  *tensor*) SOC="google"; SOCNAME="Google Tensor";;
esac

log "芯片平台：$SOCNAME（platform=$PLAT hw=$HW egl=$EGL vulkan=$GPUV）"

case "$SOC" in
  mtk)
    setprop debug.hwui.renderer skiagl
    settings put global zram_enabled 1 2>/dev/null
    settings put global cached_apps_freezer enabled 2>/dev/null
    log "已套用天玑参数：GLES 渲染 + 后台冻结 + 内存压缩"
    ;;
  qcom)
    # Adreno 的 Vulkan 是强项，渲染器一个字不改；
    # 但 SurfaceFlinger 这三个开关能实测减少掉帧（合成不平滑的那种顿）
    setprop debug.sf.latch_unsignaled 1
    setprop debug.sf.enable_gl_backpressure 1
    setprop debug.sf.enable_hwc_vds 1
    settings put global zram_enabled 1 2>/dev/null
    settings put global cached_apps_freezer enabled 2>/dev/null
    log "已套用骁龙参数：Adreno 默认渲染 + 三个合成器开关 + 后台冻结 + 内存压缩"
    ;;
  *)
    log "非骁龙/天玑平台（$SOCNAME），用通用参数，不做激进改动"
    ;;
esac
setprop persist.sys.sxos1.soc "$SOC"

# 6) 平台结论写给人看
{
  echo "SXOS1 平台适配报告"
  echo "平台判定：$SOCNAME"
  echo "ro.board.platform  = $PLAT"
  echo "ro.hardware        = $HW"
  echo "ro.hardware.egl    = $EGL"
  echo "ro.hardware.vulkan = $GPUV"
  echo "渲染器             = $(getprop debug.hwui.renderer)"
  echo "内存压缩           = $(settings get global zram_enabled)"
  if [ -f /sys/class/kgsl/kgsl-3d0/gpu_model ]; then
    echo "GPU（Adreno 型号） = $(cat /sys/class/kgsl/kgsl-3d0/gpu_model)"
  elif [ -d /sys/class/kgsl ]; then
    echo "GPU                = kgsl 在，无型号文件"
  else
    echo "GPU                = 非 kgsl 节点"
  fi
} > /sdcard/SXOS1/SOC.txt 2>/dev/null && log "平台报告已写 /sdcard/SXOS1/SOC.txt"

setprop persist.sys.sxos1.firstboot ok
date > "$MARK"
log "首次配置完成"
