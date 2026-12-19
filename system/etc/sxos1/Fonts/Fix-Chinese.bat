@echo off
chcp 65001 >nul
title SXOS1 一键修中文
echo ============================================
echo  SXOS1 一键修中文（Wine 里的中文方块）
echo ============================================
echo.
set "D=%~dp0"
if not exist "%D%NotoSansSC-Regular.ttf" (
  echo [X] 找不到 NotoSansSC-Regular.ttf，请把整个 Fonts 文件夹一起拷进来
  pause & exit /b 1
)
echo [1/2] 安装字体到 C:\windows\Fonts ...
copy /y "%D%NotoSansSC-Regular.ttf" "C:\windows\Fonts\NotoSansSC-Regular.ttf" >nul 2>&1
if errorlevel 1 (
  echo [X] 复制失败。手动操作：把 NotoSansSC-Regular.ttf 拖进 C:\windows\Fonts
) else (
  echo     OK
)
echo [2/2] 让系统把 宋体/微软雅黑/黑体 都指向它 ...
if exist "%D%FixChinese.reg" (
  reg import "%D%FixChinese.reg" >nul 2>&1
  echo     OK
) else (
  echo     [!] 缺 FixChinese.reg，跳过映射（中文仍是方块）
)
echo.
echo 完成。关掉这个窗口，**完全退出容器**再重新进一次。
pause
