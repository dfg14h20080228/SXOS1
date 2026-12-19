@echo off
chcp 65001 >nul 2>&1
setlocal enabledelayedexpansion
title SXOS1 一键安装（只装系统层）
cd /d "%~dp0"
color 0E

set "ADB=%~dp0platform-tools\adb.exe"
if not exist "%ADB%" (
  where adb >nul 2>&1 && set "ADB=adb"
)
if not exist "%ADB%" (
  echo  [失败] 找不到 adb。把压缩包完整解压，或安装 platform-tools。
  pause & exit /b 1
)
set "MOD=%~dp0SXOS1-full-module.zip"
if not exist "%MOD%" set "MOD=%~dp0SXOS1-lite-module.zip"
if not exist "%MOD%" (
  echo  [失败] 没找到系统层模块 zip（SXOS1-full-module.zip / SXOS1-lite-module.zip）
  pause & exit /b 1
)

echo.
echo  ==============================================================
echo    SXOS1 一键安装：只装系统层，不动系统分区、不清数据
echo  ==============================================================
echo.
echo  手机要求：已 root（Magisk），ARM64，USB 调试已打开
echo.

"%ADB%" start-server >nul 2>&1
"%ADB%" devices
"%ADB%" shell "su -c id" > "%TEMP%\sx.txt" 2>&1
findstr /c:"uid=0" "%TEMP%\sx.txt" >nul || (
  echo.
  echo  [!] 没拿到 root。两种可能：
  echo      1^) 手机没装 Magisk
  echo      2^) 手机上弹了授权框没点"允许"
  pause & exit /b 1
)
echo  [OK] root 正常

echo.
echo  [1/3] 推送模块...
"%ADB%" push "%MOD%" /sdcard/Download/SXOS1-module.zip
echo.
echo  [2/3] 安装...
"%ADB%" shell "su -c 'magisk --install-module /sdcard/Download/SXOS1-module.zip'"
echo.
echo  [3/3] 重启...
"%ADB%" reboot
echo.
echo  完成。开机就是金龙 + SXOS1，界面动画更快，应用列表多一个 Winlator。
echo  撤销：Magisk - 模块 - 删除 SXOS1 - 重启。
pause
