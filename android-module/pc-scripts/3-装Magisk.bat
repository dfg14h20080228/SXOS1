@echo off
chcp 65001 >nul
echo ============================================
echo  第 3 步：装 Magisk（拿到 root，后面才能装 SXOS1 模块）
echo ============================================
echo.
echo 流程（手机已经能开机进系统）：
echo   1) 手机浏览器装 Magisk App：https://github.com/topjohnwu/Magisk/releases
echo   2) 从手机官方固件里取出 boot.img（和你这台机同版本的系统包）
echo   3) Magisk App -^> 安装 -^> 选择并修补一个文件 -^> 选 boot.img
echo   4) 把生成的 magisk_patched-xxxx.img 拷到电脑
echo   5) 本脚本把这个补丁 boot 刷进去
echo.
set /p BOOT=把 magisk_patched-*.img 的路径粘贴进来: 
fastboot flash boot "%BOOT%"
if errorlevel 1 (
  echo 刷入失败：确认 bootloader 已解锁、img 是这台机同版本固件修补出来的
  pause
  exit /b 1
)
fastboot reboot
echo.
echo 重启后打开 Magisk App，能显示版本号就是 root 成功了。
pause
