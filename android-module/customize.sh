SKIPUNZIP=0
ui_print "****************************************"
ui_print "  SXOS1 系统层 v2.0"
ui_print "  1. 金龙开机画面"
ui_print "  2. 机型号显示 SXOS1"
ui_print "  3. 预装 Winlator（跑 Windows 程序）"
ui_print "****************************************"
ui_print "- 正在安装开机动画..."
ui_print "- 正在安装 Winlator..."
ui_print "- 提示：首次开机后到应用列表找 Winlator，第一次打开要下载/解压运行环境"
set_perm_recursive $MODPATH 0 0 0755 0644
set_perm $MODPATH/system/app/Winlator/Winlator.apk 0 0 0644
