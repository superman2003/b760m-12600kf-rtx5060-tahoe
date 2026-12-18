@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
if not exist ".\tahoe-kit.exe" (
  echo Please extract the complete B760M Tahoe Kit release first.
  pause
  exit /b 1
)
".\tahoe-kit.exe" -interactive
set "code=%ERRORLEVEL%"
popd
exit /b %code%
