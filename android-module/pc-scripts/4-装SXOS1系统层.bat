@echo off
chcp 65001 >nul
echo ============================================
echo  第 4 步：装上 SXOS1 系统层（金龙开机 + 品牌 + Win 兼容层）
echo ============================================
set MOD=%~dp0..\SXOS1-系统模块.zip
echo 模块文件: %MOD%
echo.
echo [1] 推到手机...
adb push "%MOD%" /sdcard/Download/SXOS1-系统模块.zip
echo.
echo [2] 用 root 直接安装（不需要手动点）...
adb shell "su -c 'magisk --install-module /sdcard/Download/SXOS1-系统模块.zip'"
echo.
echo [3] 重启生效...
adb reboot
echo.
echo 开机就是：金龙 + SXOS1 金色进度条，进系统后设置里型号显示 SXOS1，
echo 应用列表里多一个 Winlator（跑 Windows 程序用）。
echo.
echo 如果上面第 2 步报错，改用手机 Magisk App -^> 模块 -^> 从本地安装 -^> 选 Download 里的
echo SXOS1-系统模块.zip 即可。
pause
