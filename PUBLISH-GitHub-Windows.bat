@echo off
chcp 65001 >nul 2>nul
cd /d "%~dp0"
echo 即将把整个目录发布到 GitHub 仓库 tesla-usb-root-mark-panel
echo 需要 GitHub PAT（勾选 repo 权限）：https://github.com/settings/tokens
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 scripts\publish_github.py %*
) else (
  python scripts\publish_github.py %*
)
set RC=%ERRORLEVEL%
echo 退出码 %RC%
pause
exit /b %RC%
