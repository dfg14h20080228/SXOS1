@echo off
chcp 65001 >nul
title SXOS1 完整系统 一键刷入 r23
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ==========================================
echo   SXOS1 完整系统 一键刷入
echo   会清空手机数据，先备份
echo ==========================================
pause

where fastboot >nul 2>nul
if errorlevel 1 (
  echo [X] 没装 fastboot：装 Android platform-tools 并加进 PATH
  pause
  exit /b 1
)

rem ===== 1. 镜像就位 =====
if not exist "SXOS1-system-arm64.img" if not exist "SXOS1-system-arm64.img.xz" (
  echo [X] 目录里没有 SXOS1-system-arm64.img.xz
  pause
  exit /b 1
)
if not exist "SXOS1-system-arm64.img" (
  echo [1/8] 解压镜像，解压后约 2.3 GB，几分钟...
  where 7z >nul 2>nul && ( 7z x -y "SXOS1-system-arm64.img.xz" >nul ) || ( tar -xf "SXOS1-system-arm64.img.xz" )
)
if not exist "SXOS1-system-arm64.img" (
  echo [X] 解压失败：装个 7-Zip 再跑，或手动解压 .xz
  pause
  exit /b 1
)
for %%F in ("SXOS1-system-arm64.img") do set IMGSZ=%%~zF
echo     镜像 %IMGSZ% 字节
if !IMGSZ! LSS 1000000000 (
  echo [X] 镜像不到 1 GB，文件不完整，别刷
  pause
  exit /b 1
)

rem ===== 2. 等设备 =====
echo [2/8] 等手机进 fastboot：关机后按住 音量下+电源
:waitdev
fastboot devices 2>nul | findstr /r "." >nul
if errorlevel 1 (
  timeout /t 2 >nul
  goto waitdev
)
echo     已连上

rem ===== 3. 判断芯片（骁龙 / 天玑 刷法不同）=====
echo [3/8] 判断芯片...
set PLAT=
if exist "adb.exe" ( for /f "usebackq delims=" %%a in (`"adb.exe" shell getprop ro.board.platform 2^>nul`) do set PLAT=%%a )
where adb >nul 2>nul
if not defined PLAT for /f "usebackq delims=" %%a in (`adb shell getprop ro.board.platform 2^>nul`) do set PLAT=%%a
if defined PLAT set PLAT=!PLAT: =!
set SOC=
if defined PLAT (
  echo !PLAT! | findstr /i /r "^mt[0-9] ^MT[0-9]" >nul && set SOC=mtk
  echo !PLAT! | findstr /i /r "^sm[0-9] ^msm ^sdm ^kona ^lahaina ^kalama ^crow ^pineapple" >nul && set SOC=qcom
)
if not defined SOC (
  echo     判不出芯片，选一下：1=骁龙 2=天玑 3=不确定
  set /p PICK=输入 1/2/3: 
  if "!PICK!"=="1" set SOC=qcom
  if "!PICK!"=="2" set SOC=mtk
)
if "!SOC!"=="qcom" echo     芯片：高通骁龙!PLAT! → 走 fastbootd 路线
if "!SOC!"=="mtk"  echo     芯片：联发科天玑!PLAT! → 走 lk + 关校验路线
if not defined SOC echo     芯片：未判定，按通用流程走

rem ===== 4. 解锁状态 =====
for /f "tokens=2 delims=:" %%a in ('fastboot getvar unlocked 2^>^&1 ^| findstr /i "unlocked:"') do set UL=%%a
set UL=!UL: =!
if /i "!UL!"=="no" (
  echo [X] Bootloader 没解锁：先开「OEM 解锁」，再 fastboot flashing unlock，会清数据
  pause
  exit /b 1
)

rem ===== 5. 骁龙：逻辑分区必须进 fastbootd =====
for /f "tokens=2 delims=:" %%a in ('fastboot getvar current-slot 2^>^&1 ^| findstr /i "current-slot:"') do set SLOT=%%a
set SLOT=!SLOT: =!
if defined SLOT echo     当前槽位：!SLOT!
if "!SOC!"=="qcom" (
  set LOGICAL=
  for /f "tokens=2 delims=:" %%a in ('fastboot getvar is-logical:system 2^>^&1 ^| findstr /i "is-logical:system:"') do set LOGICAL=%%a
  set LOGICAL=!LOGICAL: =!
  if /i "!LOGICAL!"=="yes" (
    echo [4/8] system 是逻辑分区，切到 fastbootd...
    fastboot reboot fastboot >nul 2>nul
    timeout /t 8 >nul
    echo     屏幕显示 FASTBOOTD 就对了
  )
)

rem ===== 6. 关校验 =====
if exist "vbmeta.img" (
  echo [5/8] 关 verity / verification...
  fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
  if errorlevel 1 (
    echo [X] vbmeta 刷写失败：确认 vbmeta.img 是这台机器的原厂文件
    pause
    exit /b 1
  )
) else (
  echo [5/8] 没有 vbmeta.img，跳过。刷完卡第一屏就是缺这一步
  echo     天玑 A/B 机型还要：fastboot --disable-verity --disable-verification flash vbmeta_system vbmeta_system.img
  echo     10 秒内可 Ctrl+C 中止
  timeout /t 10 >nul
)

rem ===== 7. 腾空间 + 判断装得下 =====
echo [6/8] 删 product 逻辑分区腾空间，非动态分区报错可忽略
fastboot delete-logical-partition product_a >nul 2>nul
fastboot delete-logical-partition product_b >nul 2>nul
set PS=
for /f "tokens=3 delims=:" %%a in ('fastboot getvar partition-size:system 2^>^&1 ^| findstr /i "partition-size:system:"') do set PS=%%a
set PS=!PS: =!
set /a PMB=0
if defined PS set /a PMB=PS/1048576 2>nul
set /a IMB=IMGSZ/1048576
if !PMB! GTR 0 (
  echo     system 分区 !PMB! MB  /  镜像 !IMB! MB
  if !IMB! GTR !PMB! (
    echo     分区不够，先试扩容...
    set SYSNAME=system
    if defined SLOT set SYSNAME=system_!SLOT!
    fastboot resize-logical-partition !SYSNAME! !IMGSZ! >nul 2>nul
    timeout /t 2 >nul
    set PS2=
    for /f "tokens=3 delims=:" %%a in ('fastboot getvar partition-size:system 2^>^&1 ^| findstr /i "partition-size:system:"') do set PS2=%%a
    set PS2=!PS2: =!
    set /a PMB2=0
    if defined PS2 set /a PMB2=PS2/1048576 2>nul
    if !PMB2! GEQ !IMB! (
      echo     扩容成功：现在 !PMB2! MB
    ) else (
      echo [X] 装不下也扩不动：这机器请用轻量版 Magisk 模块，别刷整包
      pause
      exit /b 1
    )
  )
)

rem ===== 8. 刷 =====
set SYSNAME=system
if defined SLOT set SYSNAME=system_!SLOT!
echo [7/8] 刷入 !SYSNAME!，!IMB! MB，5~15 分钟，别拔线别锁屏
fastboot flash !SYSNAME! "SXOS1-system-arm64.img"
if errorlevel 1 (
  echo     换成 system 再试一次
  fastboot flash system "SXOS1-system-arm64.img"
  if errorlevel 1 (
    echo [X] 刷写失败：确认 BL 已解锁、分区名是 system、线没问题
    pause
    exit /b 1
  )
)

rem ===== 9. 清数据重启 =====
echo [8/8] 清数据、清 metadata、重启
fastboot -w
fastboot erase metadata >nul 2>nul
fastboot reboot

echo.
echo 完成。首次开机 3~8 分钟，黑屏转圈正常，别断电。
echo 开机后跑一眼体检：adb shell sh /system/etc/sxos1/check.sh
echo 全绿就能用：apk 点开装；Winlator 里新建容器装 exe。
pause
