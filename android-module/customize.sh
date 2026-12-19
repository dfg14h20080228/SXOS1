SKIPUNZIP=0
ui_print "****************************************"
ui_print "  SXOS1 系统层 v2.1"
ui_print "  1. 金龙开机画面"
ui_print "  2. 机型号显示 SXOS1"
ui_print "  3. 预装 Winlator（跑 Windows 程序）"
ui_print "  4. 系统调优：IO 预读 / 内存参数 / 日志降噪 / 动画 0.5x"
ui_print "****************************************"

API=$(getprop ro.build.version.sdk)
MEM=$(grep MemTotal /proc/meminfo 2>/dev/null | awk '{print $2}')
ui_print "- 系统 API：$API"
ui_print "- 可用内存：$((MEM/1024)) MB"
[ "$API" -lt 26 ] 2>/dev/null && ui_print "! 安卓 8 以下没测试过，出问题请卸载模块"

ui_print "- 正在安装开机动画..."
ui_print "- 正在安装 Winlator..."
ui_print "- 正在写入调优脚本..."

set_perm_recursive $MODPATH 0 0 0755 0644
[ -f $MODPATH/post-fs-data.sh ] && set_perm $MODPATH/post-fs-data.sh 0 0 0755
[ -f $MODPATH/service.sh ] && set_perm $MODPATH/service.sh 0 0 0755
[ -f $MODPATH/uninstall.sh ] && set_perm $MODPATH/uninstall.sh 0 0 0755
[ -f $MODPATH/system/app/Winlator/Winlator.apk ] && set_perm $MODPATH/system/app/Winlator/Winlator.apk 0 0 0644

ui_print "- 完成。想临时关掉调优：touch /data/adb/modules/sxos1system/no_tuning 后重启"
ui_print "- 首次开机后到应用列表找 Winlator，第一次打开要下载/解压运行环境"
