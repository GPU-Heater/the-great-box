@echo off
setlocal
chcp 65001 >nul

set "TRANSLATE_JSON_DIR=."
set "TRANSLATE_JSON_NAME=.\translate\download.json"

set "ZIM_JSON_DIR=."
set "ZIM_JSON_NAME=.\zim_files\download.json"

set "STACK_JSON_DIR=."
set "STACK_JSON_NAME=.\zim_files\stack-exchange.json"

set "PS_SCRIPT=%~dp0download.ps1"

if not exist "%PS_SCRIPT%" (
    echo [ERROR] "%PS_SCRIPT%" not found!
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" ^
    -TranslateJsonDir "%TRANSLATE_JSON_DIR%" ^
    -TranslateJsonName "%TRANSLATE_JSON_NAME%" ^
    -ZimJsonDir "%ZIM_JSON_DIR%" ^
    -ZimJsonName "%ZIM_JSON_NAME%" ^
    -StackJsonDir "%STACK_JSON_DIR%" ^
    -StackJsonName "%STACK_JSON_NAME%"

set "EXIT_CODE=%ERRORLEVEL%"
if %EXIT_CODE% neq 0 (
    echo.
    echo [ERROR] Script exited with code %EXIT_CODE%.
    pause
)

exit /b %EXIT_CODE%