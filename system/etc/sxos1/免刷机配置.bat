@echo off
chcp 65001 >nul
title SXOS1 免刷机配置（不用刷机、不用解锁、不要 root）
setlocal enabledelayedexpansion
cd /d "%~dp0"
echo ============================================================
echo  SXOS1 免刷机配置：用一根数据线，把手机配成"能开电脑软件"
echo  适合 vivo / iQOO 这类不能解锁 BL 的机器
echo ============================================================
echo.

where adb >nul 2>&1
if errorlevel 1 (
  echo [X] 没装 adb。请装 Android platform-tools，并把它的目录加进 PATH。
  echo     下载：https://developer.android.com/studio/releases/platform-tools
  pause & exit /b 1
)

echo [1/6] 找手机...（先在手机上打开 开发者选项 -^> USB 调试，插线后点"允许"）
adb start-server >nul 2>&1
set FOUND=0
for /l %%i in (1,1,30) do (
  if !FOUND!==0 (
    for /f "skip=1 tokens=2" %%d in ('adb devices') do (
      if "%%d"=="device" set FOUND=1
    )
    if !FOUND!==0 (
      timeout /t 2 >nul
    )
  )
)
if !FOUND!==0 (
  echo [X] 没连上。检查数据线是不是只能充电的线、驱动装没装、USB 调试开没开。
  pause & exit /b 1
)

for /f "delims=" %%m in ('adb shell getprop ro.product.model') do set MODEL=%%m
for /f "delims=" %%s in ('adb shell getprop ro.build.version.sdk') do set SDK=%%s
for /f "delims=" %%a in ('adb shell getprop ro.product.cpu.abilist') do set ABI=%%a
echo    已连上：!MODEL!  Android SDK !SDK!
echo    指令集：!ABI!
echo !ABI! | findstr /i arm64 >nul || (echo [X] 这台不是 arm64 手机 & pause & exit /b 1)

echo.
echo [2/6] 准备安装包...
if not exist "Winlator-11.3.apk" (
  echo    本地没有，自动下载 157 MB...
  curl -L -o "Winlator-11.3.apk" "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/Winlator-11.3.apk"
  if errorlevel 1 (
    echo [X] 下载失败。请手动下载后放到本文件同目录，改名 Winlator-11.3.apk
    pause & exit /b 1
  )
)

echo.
echo [3/6] 安装 Winlator（1~3 分钟，手机屏上别点取消）...
adb install -r -g "Winlator-11.3.apk"
if errorlevel 1 (
  echo    普通安装失败，试试覆盖重装...
  adb uninstall com.winlator >nul 2>&1
  adb install -r -g "Winlator-11.3.apk"
  if errorlevel 1 (
    echo [X] 装不上：手机可能开了"纯净模式"，去设置里关掉再跑。
    pause & exit /b 1
  )
)
echo    OK 安装成功

echo.
echo [4/6] 建投放目录...
adb shell mkdir -p /sdcard/SXOS1/PCSoftware
echo    把 exe / msi / 绿色版文件夹放进 /sdcard/SXOS1/PCSoftware > "%TEMP%\sxos1.txt"
echo    然后用 Winlator 新建容器打开它。 >> "%TEMP%\sxos1.txt"
adb push "%TEMP%\sxos1.txt" "/sdcard/SXOS1/PCSoftware/放这里.txt" >nul 2>&1
echo    OK

echo.
echo.
echo [4.5/6] 准备中文字体（修中文方块）...
adb shell mkdir -p /sdcard/SXOS1/Fonts >nul 2>&1
if exist "NotoSansSC-Regular.ttf" adb push "NotoSansSC-Regular.ttf" /sdcard/SXOS1/Fonts/NotoSansSC-Regular.ttf >nul 2>&1
echo    已放好（没有该文件就用助手 App 的 ⑤ 修中文方块）

echo [5/6] 授予全盘访问（这是能不能读到你 exe 的关键）...
adb shell appops set com.winlator MANAGE_EXTERNAL_STORAGE allow >nul 2>&1
adb shell pm grant com.winlator android.permission.READ_EXTERNAL_STORAGE >nul 2>&1
adb shell pm grant com.winlator android.permission.WRITE_EXTERNAL_STORAGE >nul 2>&1
adb shell pm grant com.winlator android.permission.POST_NOTIFICATIONS >nul 2>&1
adb shell appops get com.winlator MANAGE_EXTERNAL_STORAGE | findstr /i allow >nul
if errorlevel 1 (
  echo    [!] 没写进去。手动开：设置-应用-Winlator-权限-文件和媒体-允许管理所有文件
) else (
  echo    OK 全盘访问已允许
)
adb shell settings put global install_non_market_apps 1 >nul 2>&1
adb shell settings put global window_animation_scale 0.5 >nul 2>&1
adb shell settings put global transition_animation_scale 0.5 >nul 2>&1
adb shell settings put global animator_duration_scale 0.5 >nul 2>&1

echo.
echo [6/6] 打开 Winlator...
adb shell monkey -p com.winlator -c android.intent.category.LAUNCHER 1 >nul 2>&1

echo.
echo ────────────────────────────────────────────
echo  配好了。接下来（5 分钟）：
echo   1) Winlator 右上 + 新建容器：
echo        Box64 预设 x86_64  /  Windows 10  /  1280x720  /  显存 512MB
echo        图形驱动：办公用 WineD3D，游戏用 Turnip + DXVK
echo   2) 创建（第一次解压 1~3 分钟，断网也能解）
echo   3) 进容器 -^> This PC -^> /storage/emulated/0/SXOS1/PCSoftware
echo   4) 双击 exe 正常安装
echo  排错：手机里 /sdcard/SXOS1/装电脑软件教程.txt
echo ────────────────────────────────────────────
pause
