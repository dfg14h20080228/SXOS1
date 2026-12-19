@echo off
chcp 65001 >nul
title SXOS1 测试：电脑软件能不能跑
echo ============================================
echo  SXOS1 自检：这个容器到底能不能跑 Windows 程序
echo ============================================
echo.
echo [1/3] 试探启动记事本（Wine 自带，不用你准备任何 exe）...
start "" notepad
echo     如果刚才弹出一个"记事本"窗口，说明 GUI 程序能跑 —— 这是最关键的一条。
echo.
echo [2/3] 测试写盘 ...
echo SXOS1 OK %DATE% %TIME% > "%USERPROFILE%\Desktop\SXOS1-测试成功.txt" 2>nul
if exist "%USERPROFILE%\Desktop\SXOS1-测试成功.txt" (
  echo      [OK] 已写到桌面：SXOS1-测试成功.txt
) else (
  echo      [X] 写盘失败，容器磁盘可能只读或空间不足
)
echo.
echo [3/3] 系统信息 ...
ver
echo.
echo 结论：能看到记事本窗口 = 这台手机能跑 Windows 软件。
echo       打不开任何 exe，先看《Windows10跑软件-完整方案.md》第四节对照表。
pause
