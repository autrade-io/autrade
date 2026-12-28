@echo off
rem Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
setlocal
rem Starts the AuTrade AU discount service on this computer, for the local
rem preview at http://localhost:8080. Close this window to stop it.
title AuTrade AU discount service
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js is not installed.
  echo Install Node.js 22 LTS from https://nodejs.org and double-click this file again.
  pause
  exit /b 1
)
for /f "tokens=1 delims=." %%v in ('node -p "process.versions.node"') do set NODEMAJOR=%%v
if %NODEMAJOR% LSS 22 (
  echo This needs Node.js 22 or newer. This computer has:
  node -v
  echo Install Node.js 22 LTS from https://nodejs.org and double-click this file again.
  pause
  exit /b 1
)

if not exist "node_modules\@noble\curves\package.json" (
  echo First run: downloading the two libraries named in package-lock.json
  echo ^(@noble/curves 2.0.1 and @noble/hashes 2.0.1^) from npmjs.org into this folder.
  call npm ci --omit=dev --ignore-scripts --no-audit --no-fund
  if errorlevel 1 (
    echo The download failed. Check the internet connection and double-click this file again.
    pause
    exit /b 1
  )
)

rem Node 22 before 22.13 needs --experimental-sqlite for the daily-limit file.
set SQLFLAG=
if %NODEMAJOR% EQU 22 set SQLFLAG=--experimental-sqlite
node %SQLFLAG% --disable-warning=ExperimentalWarning scripts\start-local.js
pause
