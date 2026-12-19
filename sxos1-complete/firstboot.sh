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

setprop persist.sys.sxos1.firstboot ok
date > "$MARK"
log "首次配置完成"
