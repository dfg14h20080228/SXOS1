@echo off
chcp 65001 >nul 2>&1
setlocal enabledelayedexpansion
title SXOS1 一键刷机 v3
cd /d "%~dp0"
color 0E

set "ADB=%~dp0platform-tools\adb.exe"
set "FB=%~dp0platform-tools\fastboot.exe"
set "MODFULL=%~dp0SXOS1-full-module.zip"
set "MODLITE=%~dp0SXOS1-lite-module.zip"
set "GSIXZ=%~dp0gsi.img.xz"
set "GSIIMG=%~dp0gsi.img"

echo.
echo  ==============================================================
echo    SXOS1 一键刷机 v3
echo    安卓 + Windows 桌面，刷完开机是一条金龙
echo  ==============================================================
echo.

rem ========== 0. 自检 ==========
if not exist "%ADB%" goto :need_tools
if not exist "%GSIIMG%" if not exist "%GSIXZ%" goto :no_gsi
echo  [1/8] 包自检通过
if not exist "%MODFULL%" if not exist "%MODLITE%" (
  echo  [!] 没找到系统层模块 zip，只刷底座，装模块那步会跳过
)
"%ADB%" start-server >nul 2>&1

rem ========== 1. 找设备 ==========
echo.
echo  [2/8] 正在找手机...
"%ADB%" devices > "%TEMP%\sxos1_dev.txt" 2>&1
findstr /i "unauthorized" "%TEMP%\sxos1_dev.txt" >nul && (
  echo.
  echo  [!] 手机还没授权：看手机屏幕点"允许 USB 调试"，然后重跑本脚本。
  pause & exit /b 1
)
set "DEV="
for /f "tokens=1,2" %%a in ('findstr /r /c:"device$" "%TEMP%\sxos1_dev.txt"') do set "DEV=%%a"
if not "!DEV!"=="" goto :have_adb

"%FB%" devices > "%TEMP%\sxos1_fb.txt" 2>&1
findstr /r /c:"fastboot$" "%TEMP%\sxos1_fb.txt" >nul && (
  echo  [OK] 手机已在刷机模式，直接进第 4 步
  goto :flash_gsi
)
echo.
echo  [失败] 没找到手机。按顺序检查：
echo         1^) 数据线能传数据（不是只能充电的线），别接 USB 集线器
echo         2^) 设置 - 关于手机 - 连点版本号 7 次，开开发者选项
echo         3^) 开发者选项里"USB 调试"已打开
echo         4^) 电脑装了手机驱动（小米/OPPO 官网有）
pause & exit /b 1

rem ========== 2. 读机型 ==========
:have_adb
echo.
echo  [3/8] 正在识别手机...
for /f "delims=" %%m in ('"%ADB%" shell getprop ro.product.model 2^>nul') do set "MODEL=%%m"
for /f "delims=" %%m in ('"%ADB%" shell getprop ro.product.cpu.abilist 2^>nul') do set "ABI=%%m"
for /f "delims=" %%m in ('"%ADB%" shell getprop ro.treble.enabled 2^>nul') do set "TREBLE=%%m"
for /f "delims=" %%m in ('"%ADB%" shell getprop ro.boot.slot_suffix 2^>nul') do set "SLOT=%%m"
for /f "delims=" %%m in ('"%ADB%" shell getprop ro.build.version.release 2^>nul') do set "ANDVER=%%m"
for /f "delims=" %%m in ('"%ADB%" shell dumpsys battery ^| findstr /i "level" 2^>nul') do set "BATLINE=%%m"
echo        机型：!MODEL!
echo        安卓：!ANDVER!   架构：!ABI!
echo        Treble：!TREBLE!   分区：!SLOT!
echo        电量：!BATLINE!

echo !ABI! | findstr /i "arm64" >nul
if errorlevel 1 (
  echo.
  echo  [不支持] 这台不是 64 位 ARM，SXOS1 跑不了，换机器。
  pause & exit /b 1
)

rem 电量低于 25% 直接劝退，刷机中途断电最容易出问题
for /f "tokens=2 delims=:" %%n in ("!BATLINE!") do set "BAT=%%n"
set /a BAT=%BAT: =%
if !BAT! LSS 25 (
  echo.
  echo  [!] 电量只有 !BAT!%%，先充到 30%% 以上再刷，中途断电风险很大。
  pause & exit /b 1
)

set "HASROOT=0"
"%ADB%" shell "su -c id" > "%TEMP%\sxos1_root.txt" 2>nul
findstr /c:"uid=0" "%TEMP%\sxos1_root.txt" >nul && set "HASROOT=1"
if "!HASROOT!"=="1" goto :install_module

rem ========== 3. 没 root：刷底座 ==========
echo.
echo  [4/8] 这台没有 root，只能先刷安卓底座 -^> 再装系统层。
echo.
echo        刷底座会清空手机全部数据，请先备份照片/微信。
echo        还要求 bootloader 已解锁，否则刷不进去。
echo.
choice /c YN /n /m "  现在开始刷底座？ Y=开始  N=退出 : "
if errorlevel 2 exit /b 0

echo.
echo  正在重启到刷机模式...
"%ADB%" reboot bootloader
timeout /t 8 /nobreak >nul

:flash_gsi
set /a TRY=0
:wait_fb
"%FB%" devices > "%TEMP%\sxos1_fb.txt" 2>&1
findstr /r /c:"fastboot$" "%TEMP%\sxos1_fb.txt" >nul && goto :fb_ok
set /a TRY+=1
if !TRY! GEQ 15 (
  echo.
  echo  [失败] 手机没进刷机模式。可能没解锁 bootloader 或驱动没装。
  echo         手机屏幕上是不是停在 fastboot 界面？然后再重跑。
  pause & exit /b 1
)
timeout /t 4 /nobreak >nul
goto :wait_fb

:fb_ok
echo  [OK] 已进入刷机模式
"%FB%" getvar current-slot > "%TEMP%\sxos1_slot.txt" 2>&1
findstr /i "current-slot" "%TEMP%\sxos1_slot.txt" >nul && (
  for /f "tokens=2" %%s in ('findstr /i "current-slot" "%TEMP%\sxos1_slot.txt"') do echo        当前槽位：%%s
)

echo.
echo  [5/8] 准备镜像...
if not exist "%GSIIMG%" (
  if not exist "%GSIXZ%" goto :no_gsi
  echo        解压 gsi.img.xz（891 MB -^> 约 2.2 GB，1-3 分钟）...
  if exist "%~dp07zr.exe" (
    "%~dp07zr.exe" x "%~dp0gsi.img.xz" -y -o"%~dp0" >nul
  ) else (
    where 7z >nul 2>&1 || goto :need_7z
    7z x "%~dp0gsi.img.xz" -y -o"%~dp0" >nul
  )
  if not exist "%GSIIMG%" (
    echo  [失败] 解压失败，磁盘要留至少 3 GB 空闲。
    pause & exit /b 1
  )
)
echo  [OK] 镜像就绪

echo.
echo  [6/8] 关掉 AVB 校验（刷第三方系统必须，不关会停在开机 logo）...
if exist "%~dp0vbmeta.img" (
  "%FB%" --disable-verity --disable-verification flash vbmeta "%~dp0vbmeta.img"
  if errorlevel 1 (
    echo  [!] vbmeta 刷写失败。多半是 BL 没解锁。
    echo      从原厂固件里取出 vbmeta.img，改名放到本目录再重跑。
  ) else (
    echo  [OK] vbmeta 已刷入并禁用校验
  )
) else (
  echo  [!] 没找到 vbmeta.img
  echo      A/B 机型不关校验常常起不来。请从原厂固件包里提取 vbmeta.img
  echo      放到本目录后重跑；或者确认你这台机 BL 已解锁并能容忍校验。
)

echo.
echo  [7/8] 释放逻辑分区空间并刷入系统...
"%FB%" delete-logical-partition product_a >nul 2>&1
"%FB%" delete-logical-partition product >nul 2>&1
echo        开始刷 system，3-15 分钟，别拔线别断电...
"%FB%" -S 64M flash system "%GSIIMG%"
if errorlevel 1 (
  echo.
  echo  [失败] 没刷进去。对号排查：
  echo         a^) 提示 not allowed / permission denied -^> bootloader 没解锁
  echo         b^) 提示 data too large / 卡住 -^> 换 USB 口或换数据线，别用集线器
  echo         c^) 提示 no such partition -^> 这台是 A-only，需要 aonly 版镜像
  echo         d^) 空间不足 -^> 手动再跑：
  echo              fastboot delete-logical-partition system_a
  echo              fastboot delete-logical-partition system
  pause & exit /b 1
)
echo  [OK] 系统镜像刷入完成

echo.
echo  [8/8] 清数据并重启...
"%FB%" -w
"%FB%" reboot
echo.
echo  ==============================================================
echo   底座刷好了。手机会停在开机动画 5-15 分钟（在优化应用），别断电。
echo.
echo   进系统后还要两步：
echo     1. 装 Magisk 拿 root（用原厂 boot.img 修补后刷入）
echo     2. 再双击一次本脚本，会自动走轻量路装 SXOS1 系统层
echo  ==============================================================
pause
exit /b 0

rem ========== 4. 有 root：只装系统层 ==========
:install_module
echo.
echo  [4/8] 检测到 root，走轻量路：只装 SXOS1 系统层
echo        不刷底座、不清数据，3-5 分钟完成。
echo.
if exist "%MODFULL%" (
  set "MOD=%MODFULL%"
  echo        使用完整版模块（含 Winlator，158 MB）
) else (
  set "MOD=%MODLITE%"
  echo        使用精简版模块（不含 Winlator）
)
echo.
echo  [5/8] 推送模块到手机...
"%ADB%" push "%MOD%" /sdcard/Download/SXOS1-module.zip
if errorlevel 1 (
  echo  [失败] 文件没推进手机，检查数据线和存储空间。
  pause & exit /b 1
)

echo.
echo  [6/8] 安装模块...
"%ADB%" shell "su -c 'magisk --install-module /sdcard/Download/SXOS1-module.zip'"
echo.
"%ADB%" shell "su -c 'ls -d /data/adb/modules/sxos1system'" > "%TEMP%\sxos1_mod.txt" 2>&1
findstr /i "sxos1system" "%TEMP%\sxos1_mod.txt" >nul
if errorlevel 1 (
  echo  [!] 自动装好像没成，改用手机端两步：
  echo      打开 Magisk - 模块 - 从本地安装 - 选 Download/SXOS1-module.zip
  echo      装完重启，效果一样。
  pause & exit /b 1
)
echo  [OK] 模块已写入

echo.
echo  [7/8] 重启生效...
"%ADB%" reboot
echo  [8/8] 完成
echo.
echo  ==============================================================
echo   重启后你会看到：
echo     · 开机：一条金龙 + SXOS1 + 金色进度条
echo     · 设置 - 关于手机：型号显示 SXOS1
echo     · 应用列表：Winlator（Windows 环境，能跑 exe）
echo     · 动画更快、界面更跟手（动画缩放 0.5 + 系统调优）
echo.
echo   想撤销：Magisk 里删掉 SXOS1 模块 - 重启，全部恢复。
echo   调优日志：adb shell cat /data/local/tmp/sxos1_tuning.log
echo  ==============================================================
pause
exit /b 0

rem ========== 异常出口 ==========
:need_tools
echo  [失败] 找不到 platform-tools\adb.exe
echo         请把整个压缩包完整解压后再运行，不要只拖出 bat 文件。
echo         或者单独下载 platform-tools 解压到本目录。
pause & exit /b 1

:no_gsi
echo  [失败] 没找到系统镜像（gsi.img 或 gsi.img.xz）。
echo         下载 arm64 A/B 版 GSI 后重命名为 gsi.img（或 gsi.img.xz）放到本目录：
echo         https://github.com/phhusson/treble_experimentations/releases
pause & exit /b 1

:need_7z
echo  [失败] 需要 7zr.exe 解压镜像。包里应该带，若丢了去 7-zip.org 下 7zr.exe 放本目录。
pause & exit /b 1
