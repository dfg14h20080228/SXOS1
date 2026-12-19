@echo off
chcp 65001 >nul
title SXOS1 完整系统一键刷入
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ==========================================
echo   SXOS1 完整系统 · 一键刷入（安卓+Windows）
echo   会清空手机数据，确认已备份
echo ==========================================
pause

where fastboot >nul 2>nul
if errorlevel 1 (
  echo [X] 没装 fastboot，请先装 Android platform-tools 并加入 PATH
  pause & exit /b 1
)

if not exist "SXOS1-system-arm64.img" (
  if not exist "SXOS1-system-arm64.img.xz" (
    echo [X] 目录里没有镜像文件
    pause & exit /b 1
  )
  echo [1/6] 解压镜像（3 GB，请耐心）...
  where 7z >nul 2>nul && ( 7z x -y "SXOS1-system-arm64.img.xz" ) || ( tar -xf "SXOS1-system-arm64.img.xz" )
)
if not exist "SXOS1-system-arm64.img" (
  echo [X] 解压失败：装个 7-Zip 再跑，或手动解压 .xz
  pause & exit /b 1
)

echo [2/6] 等手机进 fastboot（关机后按住 音量下+电源）...
:waitdev
fastboot devices | findstr /r "." >nul
if errorlevel 1 ( timeout /t 2 >nul & goto waitdev )

echo [3/6] 已连接，10 秒后开始（Ctrl+C 可取消）
timeout /t 10 >nul

if exist "vbmeta.img" (
  echo [4/6] 关闭 verity...
  fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
) else (
  echo [4/6] 未提供 vbmeta.img，跳过关校验
)

echo 删除 product 逻辑分区（非动态分区会报错，忽略）
fastboot delete-logical-partition product_a >nul 2>nul
fastboot delete-logical-partition product_b >nul 2>nul

echo [5/6] 刷入系统分区（3 GB，5~15 分钟，别拔线）
fastboot flash system SXOS1-system-arm64.img
if errorlevel 1 (
  echo [X] 刷写失败：确认 BL 已解锁、分区名为 system
  pause & exit /b 1
)

echo [6/6] 清数据并重启
fastboot -w
fastboot reboot

echo 完成。首次开机 3~8 分钟。
pause
