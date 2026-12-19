#!/system/bin/sh
# SXOS1 首次开机自愈脚本（只跑一次，由 sxos1.rc 在 boot_completed 触发）
# 目的：让"刷完就能装 apk、就能开电脑软件"这件事不用你手动点任何设置。
MARK=/data/local/tmp/sxos1.firstboot.done
[ -f "$MARK" ] && { echo "已执行过，跳过"; exit 0; }

log() { echo "[SXOS1] $*"; }

# 1) 投放目录（用户能直接看到的那个）
mkdir -p /sdcard/SXOS1/PCSoftware 2>/dev/null
[ -f /sdcard/SXOS1/使用说明.txt ] || cp /system/etc/sxos1/readme.txt /sdcard/SXOS1/使用说明.txt 2>/dev/null
[ -f /sdcard/SXOS1/PCSoftware/放这里.txt ] || cp /system/etc/sxos1/PCSoftware-放这里.txt /sdcard/SXOS1/PCSoftware/放这里.txt 2>/dev/null
cp /system/etc/sxos1/check.sh /sdcard/SXOS1/自检.sh 2>/dev/null
cp /system/etc/sxos1/装电脑软件教程.txt /sdcard/SXOS1/装电脑软件教程.txt 2>/dev/null
chmod 0755 /sdcard/SXOS1/自检.sh 2>/dev/null
log "投放目录 /sdcard/SXOS1/PCSoftware 就绪"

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

# 3) 允许装未知来源 apk（文件管理器点开就能装）
settings put global install_non_market_apps 1 2>/dev/null
settings put secure install_non_market_apps 1 2>/dev/null
# 4) 动画 0.5x，滑动更跟手（build.prop 管不到这里）
settings put global window_animation_scale 0.5 2>/dev/null
settings put global transition_animation_scale 0.5 2>/dev/null
settings put global animator_duration_scale 0.5 2>/dev/null
log "系统设置已写入"

setprop persist.sys.sxos1.firstboot ok
date > "$MARK"
log "首次配置完成"
