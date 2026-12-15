@echo off
setlocal EnableDelayedExpansion
title BlogReader
cd /d "%~dp0"
if errorlevel 1 (
    echo [ERROR] Could not switch to the BlogReader folder.
    exit /b 1
)

if exist "%ProgramFiles%\Tailscale\tailscale.exe" set "PATH=%ProgramFiles%\Tailscale;%PATH%"
if exist "%ProgramFiles%\nodejs\node.exe" set "PATH=%ProgramFiles%\nodejs;%PATH%"
set "PATH=%LOCALAPPDATA%\Programs\Python\Python312;%LOCALAPPDATA%\Programs\Python\Python312\Scripts;%PATH%"

set BACKEND_PORT=8000
set FRONTEND_PORT=5173

echo.
echo   ==========================================
echo     BlogReader - Starting...
echo   ==========================================
echo.

:: Run setup automatically if runtimes, dependencies, or configuration are missing
echo [CHECK] Checking application dependencies...
set "NEED_SETUP=0"
if not exist "venv\Scripts\python.exe" set "NEED_SETUP=1"
if not exist "frontend\node_modules\vite\bin\vite.js" set "NEED_SETUP=1"
if not exist ".env" set "NEED_SETUP=1"
if exist "venv\Scripts\python.exe" (
    venv\Scripts\python.exe -c "import fastapi, uvicorn, feedparser, httpx, bs4, lxml, apscheduler, dotenv, yaml, requests, truststore, trafilatura, multipart" >nul 2>&1
    if errorlevel 1 set "NEED_SETUP=1"
)
node --version >nul 2>&1
if errorlevel 1 set "NEED_SETUP=1"
call npm --version >nul 2>&1
if errorlevel 1 set "NEED_SETUP=1"
call npm ls --depth=0 --prefix frontend >nul 2>&1
if errorlevel 1 set "NEED_SETUP=1"

if "!NEED_SETUP!"=="1" (
    echo [INFO]  Setup is missing or incomplete. Installing required components...
    call setup.bat
    if errorlevel 1 (
        echo [ERROR] Automatic setup failed. Resolve the error above and retry.
        exit /b 1
    )
    if exist "%ProgramFiles%\nodejs\node.exe" set "PATH=%ProgramFiles%\nodejs;%PATH%"
    set "PATH=%LOCALAPPDATA%\Programs\Python\Python312;%LOCALAPPDATA%\Programs\Python\Python312\Scripts;%PATH%"
)

if not exist "venv\Scripts\python.exe" (
    echo [ERROR] Python virtual environment is missing after setup.
    exit /b 1
)
if not exist "frontend\node_modules\vite\bin\vite.js" (
    echo [ERROR] Frontend packages are missing after setup.
    exit /b 1
)
if not exist ".env" (
    echo [ERROR] .env is missing after setup.
    exit /b 1
)
node --version >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Node.js is not available on PATH.
    exit /b 1
)
for /f "tokens=*" %%v in ('venv\Scripts\python.exe --version 2^>^&1') do echo [OK]    %%v found
for /f "tokens=*" %%v in ('node --version') do echo [OK]    Node.js %%v found
echo [OK]    Setup looks good

echo.
echo   ==========================================
echo   Frontend  ^>^>  http://localhost:%FRONTEND_PORT%
echo   Backend   ^>^>  http://localhost:%BACKEND_PORT%
echo   API Docs  ^>^>  http://localhost:%BACKEND_PORT%/docs
echo   ==========================================
echo.

:: ── Kill existing processes on our ports ─────────────────
echo [INFO]  Clearing ports %BACKEND_PORT% and %FRONTEND_PORT%...
for /f "tokens=5" %%a in ('netstat -aon 2^>nul ^| findstr /r ":%BACKEND_PORT%[^0-9]"') do (
    if not "%%a"=="0" taskkill /F /PID %%a >nul 2>&1
)
for /f "tokens=5" %%a in ('netstat -aon 2^>nul ^| findstr /r ":%FRONTEND_PORT%[^0-9]"') do (
    if not "%%a"=="0" taskkill /F /PID %%a >nul 2>&1
)
powershell -NoProfile -Command "Start-Sleep -Seconds 1"

:: ── Start backend ─────────────────────────────────────────
echo [INFO]  Starting backend...
start "BlogReader - Backend" /min /D "%CD%" cmd /c "venv\Scripts\python.exe backend\main.py >nul 2>&1"

:: Wait up to 15s for backend
echo [INFO]  Waiting for backend to be ready (up to 15 seconds)...
set READY=0
for /l %%i in (1,1,15) do (
    if !READY!==0 (
        curl -sf "http://localhost:%BACKEND_PORT%/api/health" >nul 2>&1
        if not errorlevel 1 (
            echo [OK]    Backend is ready
            set READY=1
        ) else (
            powershell -NoProfile -Command "Start-Sleep -Seconds 1"
        )
    )
)
if !READY!==0 (
    echo.
    echo   !! Backend failed to start !!
    echo.
    echo   What to check:
    echo   1. Open backend.log in this folder to see the error
    echo   2. Make sure no other app is using port %BACKEND_PORT%
    echo   3. Try running setup.bat again
    echo.
    exit /b 1
)

:: ── Start frontend ────────────────────────────────────────
echo [INFO]  Starting frontend...
start "BlogReader - Frontend" /min /D "%CD%\frontend" cmd /c "npm run dev > ""%CD%\frontend.log"" 2>&1"
powershell -NoProfile -Command "Start-Sleep -Seconds 3"
echo [OK]    Frontend starting up...

:: ── Open browser ──────────────────────────────────────────
echo [INFO]  Opening browser...
start "" "http://localhost:%FRONTEND_PORT%"

:: Print the private Tailscale URL when this computer is connected
set "TAILSCALE_IP="
for /f "tokens=*" %%i in ('tailscale ip -4 2^>nul') do set "TAILSCALE_IP=%%i"
if not defined TAILSCALE_IP goto tailscale_not_connected
echo.
echo   Private phone URL (Tailscale):
echo   http://%TAILSCALE_IP%:%FRONTEND_PORT%
echo   Sign in to Tailscale on your phone with the same account.
goto tailscale_done

:tailscale_not_connected
echo.
echo [INFO]  For private phone access, install and sign in to Tailscale
echo         on this PC and your phone with the same account.
echo         Then open this PC's Tailscale IP on port %FRONTEND_PORT% on your phone.

:tailscale_done

:: ── Done ─────────────────────────────────────────────────
echo.
echo   ==========================================
echo   BlogReader is running!
echo   ==========================================
echo.
echo   Open this link in your browser:
echo   http://localhost:%FRONTEND_PORT%
echo.
echo   To STOP: run stop.bat
echo            or close the two minimized windows in the taskbar
echo.
echo   Logs (if something goes wrong):
echo     backend.log   -- backend output
echo     frontend.log  -- frontend output
echo.
exit /b 0
