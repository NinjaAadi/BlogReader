@echo off
setlocal
title BlogReader - Setup
cd /d "%~dp0"
if errorlevel 1 (
    echo [ERROR] Could not switch to the BlogReader folder.
    exit /b 1
)

echo.
echo   BlogReader - Setup
echo   ==========================================
echo.

:: Check Python
echo [INFO]  Checking Python...
python --version >nul 2>&1
if not errorlevel 1 (
    set "PYTHON=python"
    goto python_ok
)
py --version >nul 2>&1
if not errorlevel 1 (
    set "PYTHON=py"
    goto python_ok
)
echo [INFO]  Python is missing; installing Python 3.12 with winget...
where winget >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Python is missing and winget is unavailable.
    echo         Install Python 3.12 from https://python.org, then rerun setup.bat.
    exit /b 1
)
winget install --id Python.Python.3.12 --exact --scope user --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
if errorlevel 1 (
    echo [ERROR] Automatic Python installation failed.
    exit /b 1
)
set "PATH=%LOCALAPPDATA%\Programs\Python\Python312;%LOCALAPPDATA%\Programs\Python\Python312\Scripts;%PATH%"
python --version >nul 2>&1
if not errorlevel 1 (
    set "PYTHON=python"
    goto python_ok
)
py --version >nul 2>&1
if not errorlevel 1 (
    set "PYTHON=py"
    goto python_ok
)
echo [ERROR] Python was installed but could not be found on PATH.
echo         Restart the terminal and rerun setup.bat.
exit /b 1

:python_ok
for /f "tokens=*" %%v in ('%PYTHON% --version 2^>^&1') do echo [OK]     Found %%v

:: Check Node.js
echo [INFO]  Checking Node.js...
node --version >nul 2>&1
if errorlevel 1 (
    echo [INFO]  Node.js is missing; installing the LTS version with winget...
    where winget >nul 2>&1
    if errorlevel 1 (
        echo [ERROR] Node.js is missing and winget is unavailable.
        echo         Install Node.js LTS from https://nodejs.org, then rerun setup.bat.
        exit /b 1
    )
    winget install --id OpenJS.NodeJS.LTS --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    if errorlevel 1 (
        echo [ERROR] Automatic Node.js installation failed.
        exit /b 1
    )
    if exist "%ProgramFiles%\nodejs\node.exe" set "PATH=%ProgramFiles%\nodejs;%PATH%"
    node --version >nul 2>&1
    if errorlevel 1 (
        echo [ERROR] Node.js was installed but could not be found on PATH.
        echo         Restart the terminal and rerun setup.bat.
        exit /b 1
    )
)
for /f "tokens=*" %%v in ('node --version') do echo [OK]     Found Node.js %%v

:: Check Tailscale for private phone access
echo [INFO]  Checking Tailscale...
if exist "%ProgramFiles%\Tailscale\tailscale.exe" set "PATH=%ProgramFiles%\Tailscale;%PATH%"
tailscale version >nul 2>&1
if errorlevel 1 (
    echo [INFO]  Tailscale is missing; installing it with winget...
    where winget >nul 2>&1
    if errorlevel 1 (
        echo [ERROR] Tailscale is missing and winget is unavailable.
        echo         Install it from https://tailscale.com/download, then rerun setup.bat.
        exit /b 1
    )
    winget install --id Tailscale.Tailscale --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    if errorlevel 1 (
        echo [ERROR] Automatic Tailscale installation failed.
        exit /b 1
    )
    if exist "%ProgramFiles%\Tailscale\tailscale.exe" set "PATH=%ProgramFiles%\Tailscale;%PATH%"
    tailscale version >nul 2>&1
    if errorlevel 1 (
        echo [ERROR] Tailscale was installed but could not be found on PATH.
        echo         Restart the terminal and rerun setup.bat.
        exit /b 1
    )
)
echo [OK]    Tailscale is installed

:: Create the Python virtual environment if needed
echo.
echo [INFO]  Setting up Python virtual environment...
if not exist "venv\Scripts\python.exe" (
    %PYTHON% -m venv venv
    if errorlevel 1 (
        echo [ERROR] Failed to create the Python virtual environment.
        exit /b 1
    )
    echo [OK]    Created virtual environment at .\venv
) else (
    echo [INFO]  Using existing virtual environment
)

:: Install Python dependencies
echo.
echo [INFO]  Installing Python dependencies...
venv\Scripts\python.exe -m pip install --upgrade pip -q
if errorlevel 1 (
    echo [ERROR] Failed to upgrade pip.
    exit /b 1
)
venv\Scripts\python.exe -m pip install -r requirements.txt -q
if errorlevel 1 (
    echo [ERROR] Failed to install Python dependencies.
    exit /b 1
)
echo [OK]    Python dependencies installed

:: Install the exact frontend dependencies from the lockfile
echo.
echo [INFO]  Installing frontend dependencies...
pushd frontend
if errorlevel 1 (
    echo [ERROR] Could not access the frontend folder.
    exit /b 1
)
call npm ci --no-audit --no-fund --silent
if errorlevel 1 (
    popd
    echo [ERROR] Failed to install frontend dependencies.
    exit /b 1
)
popd
echo [OK]    Frontend dependencies installed

:: Create local configuration only on first run
echo.
echo [INFO]  Setting up .env file...
if not exist ".env" (
    if not exist ".env.example" (
        echo [ERROR] .env.example is missing; cannot create .env.
        exit /b 1
    )
    copy /y ".env.example" ".env" >nul
    if errorlevel 1 (
        echo [ERROR] Failed to create .env from .env.example.
        exit /b 1
    )
    venv\Scripts\python.exe -c "from pathlib import Path; import re; p=Path('.env'); s=p.read_text(encoding='utf-8-sig'); value='DATABASE_URL='+str(Path('blog_notifier.db').resolve()); s,n=re.subn(r'(?m)^DATABASE_URL=.*$', lambda _: value, s); p.write_text(s if n else s.rstrip()+'\n'+value+'\n', encoding='utf-8')"
    if errorlevel 1 (
        echo [ERROR] Failed to configure DATABASE_URL in .env.
        exit /b 1
    )
    echo [OK]    Created .env from .env.example
    echo [INFO]  Telegram credentials are optional; add BOT_TOKEN and CHAT_ID to .env to enable notifications.
) else (
    echo [INFO]  Existing .env found - preserving your configuration
)

:: Initialise the database and load configured sources
echo.
echo [INFO]  Initialising database...
venv\Scripts\python.exe -c "import sys; sys.path.insert(0,'backend'); from dotenv import load_dotenv; load_dotenv('.env'); from db import init_db, load_sources_from_yaml; init_db(); load_sources_from_yaml(); print('Database ready.')"
if errorlevel 1 (
    echo [ERROR] Failed to initialise the database.
    exit /b 1
)
echo [OK]    Database created and sources loaded

echo.
echo   ==========================================
echo   Setup complete!
echo   ==========================================
echo.
echo   Sign in to Tailscale on this PC and your phone with the same account
echo   to use the private phone URL printed by start.bat.
echo   Run start.bat when you are ready to launch BlogReader.
echo.
exit /b 0
