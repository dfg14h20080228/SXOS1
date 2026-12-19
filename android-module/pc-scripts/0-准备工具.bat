@echo off
chcp 65001 >nul
echo ============================================
echo  第 0 步：准备电脑上的工具（只需一次）
echo ============================================
echo.
echo 需要两样东西，放在同一个文件夹里：
echo   1) platform-tools（含 adb.exe / fastboot.exe）
echo      https://developer.android.com/studio/releases/platform-tools
echo   2) 不用别的
echo.
echo 检查你现在有没有：
where adb
where fastboot
echo.
echo 上面两行如果都有路径输出，就可以进入第 1 步了。
pause
