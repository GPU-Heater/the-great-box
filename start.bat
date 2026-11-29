@echo off
setlocal
cd /d "%~dp0"

set "PYTHON_EXE="
set "INSTALL_DEPENDENCIES=0"

if defined VIRTUAL_ENV if exist "%VIRTUAL_ENV%\Scripts\python.exe" set "PYTHON_EXE=%VIRTUAL_ENV%\Scripts\python.exe"
if not defined PYTHON_EXE if exist "%~dp0.venv\Scripts\python.exe" set "PYTHON_EXE=%~dp0.venv\Scripts\python.exe"
if not defined PYTHON_EXE if exist "%~dp0venv\Scripts\python.exe" set "PYTHON_EXE=%~dp0venv\Scripts\python.exe"

if not defined PYTHON_EXE (
    where py >nul 2>nul
    if not errorlevel 1 (
        py -3 -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)"
        if errorlevel 1 (
            echo Python 3.10 or newer is required.
            pause
            exit /b 1
        )
        py -3 -m venv "%~dp0.venv"
    ) else (
        where python >nul 2>nul
        if errorlevel 1 (
            echo Python 3 was not found. Install Python and try again.
            pause
            exit /b 1
        )
        python -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)"
        if errorlevel 1 (
            echo Python 3.10 or newer is required.
            pause
            exit /b 1
        )
        python -m venv "%~dp0.venv"
    )
    set "PYTHON_EXE=%~dp0.venv\Scripts\python.exe"
    set "INSTALL_DEPENDENCIES=1"
)

"%PYTHON_EXE%" -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)"
if errorlevel 1 (
    echo Python 3.10 or newer is required.
    pause
    exit /b 1
)

if "%INSTALL_DEPENDENCIES%"=="1" (
    "%PYTHON_EXE%" -m pip install -r "%~dp0requirements.txt"
    if errorlevel 1 (
        echo Dependency installation failed.
        pause
        exit /b 1
    )
)

"%PYTHON_EXE%" app.py
set "APP_EXIT_CODE=%ERRORLEVEL%"
pause
exit /b %APP_EXIT_CODE%
