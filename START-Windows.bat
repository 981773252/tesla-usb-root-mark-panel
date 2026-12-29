@echo off
chcp 65001 >nul 2>nul
setlocal
cd /d "%~dp0"

echo ============================================================
echo   Tesla USB Root · Mark 面板（Windows 一键启动）
echo ============================================================

if not exist "app.py" (
  echo [错误] 缺少 app.py，请把整个压缩包完整解压后再运行本文件。
  pause
  exit /b 1
)
if not exist "ui\index.html" (
  echo [错误] 缺少 ui\index.html，请把整个压缩包完整解压后再运行本文件。
  pause
  exit /b 1
)

set "PY="
if exist "%~dp0runtime\python.exe" (
  "%~dp0runtime\python.exe" -c "import sys; sys.exit(0 if sys.version_info >= (3,9) else 1)" >nul 2>nul
  if not errorlevel 1 set PY="%~dp0runtime\python.exe"
)
if defined PY goto :havepy
where py >nul 2>nul
if not errorlevel 1 (
  py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3,9) else 1)" >nul 2>nul
  if not errorlevel 1 set "PY=py -3"
)
if not defined PY (
  where python >nul 2>nul
  if not errorlevel 1 (
    python -c "import sys; sys.exit(0 if sys.version_info >= (3,9) else 1)" >nul 2>nul
    if not errorlevel 1 set "PY=python"
  )
)
if not defined PY (
  echo [错误] 未找到 Python 3.9 及以上版本。
  echo 请到 https://www.python.org/downloads/windows/ 下载安装，
  echo 安装时务必勾选 "Add python.exe to PATH"，然后重新双击本文件。
  pause
  exit /b 1
)

:havepy
echo 正在启动面板并自动打开浏览器（仅监听 127.0.0.1）…
echo ------------------------------------------------------------
%PY% app.py %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo ------------------------------------------------------------
  echo [提示] 服务退出码 %RC%，请把上方输出截图发给维护者。
  pause
)
endlocal & exit /b %RC%
