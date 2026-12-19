@echo off
chcp 65001 >nul
echo ============================================
echo  第 2 步：刷入 SXOS1 的安卓底座（GSI）
echo ============================================
echo.
echo 【必读】
echo  - 会清空手机数据，先备份照片/微信
echo  - 手机必须先解锁 bootloader，否则刷不进去
echo  - 镜像要选 arm64：A/B 机型选 system-arm64-ab-*.img，A-only 选 system-arm64-aonly-*.img
echo    下载页：https://github.com/phhusson/treble_experimentations/releases
echo.
set /p IMG=把 system.img 的完整路径粘贴进来（可以把文件直接拖进这个窗口）: 
echo.
echo [1] 检查 fastboot 连接...
fastboot devices
echo.
echo [2] 关掉 AVB 校验（刷第三方系统必须，不然开不了机）...
fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img 2>nul
if errorlevel 1 echo   （这台机没有 vbmeta.img 就跳过，正常）
echo.
echo [3] 刷入系统分区...
fastboot flash system "%IMG%"
if errorlevel 1 (
  echo.
  echo 刷入失败。常见三种原因：
  echo   a) bootloader 没解锁 ^(提示 not allowed^)
  echo   b) 镜像不是 arm64 对应的 ab/aonly 版本
  echo   c) 逻辑分区空间不够，先跑这两条再刷：
  echo      fastboot delete-logical-partition product_a
  echo      fastboot delete-logical-partition product
  pause
  exit /b 1
)
echo.
echo [4] 清数据 + 重启...
fastboot -w
fastboot reboot
echo.
echo 首次开机会停在开机动画 5-15 分钟（在优化应用），别断电。
pause
