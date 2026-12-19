@echo off
chcp 65001 >nul
echo ============================================
echo  第 1 步：查这台手机能不能刷（只读，不改任何东西）
echo ============================================
echo.
echo [1] 设备列表（要显示 device；显示 unauthorized 就在手机上点"允许"）
adb devices
echo.
echo [2] 机型 / 厂商 / 芯片 / 系统版本
adb shell getprop ro.product.model
adb shell getprop ro.product.manufacturer
adb shell getprop ro.board.platform
adb shell getprop ro.build.version.release
echo.
echo [3] CPU 架构（必须有 arm64-v8a）
adb shell getprop ro.product.cpu.abilist
echo.
echo [4] Treble 支持（必须是 true，否则刷不了通用系统）
adb shell getprop ro.treble.enabled
echo.
echo [5] 分区方案（输出 _a 或 _b 是 A/B；空的是 A-only）
adb shell getprop ro.boot.slot_suffix
echo.
echo [6] 有没有 root（有输出就是已 root）
adb shell "su -c id" 2>nul
echo.
echo ============================================
echo  把这整屏截图发我，我给你对号入座
echo ============================================
pause
