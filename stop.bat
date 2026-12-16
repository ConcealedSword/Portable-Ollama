@echo off
setlocal enabledelayedexpansion
set "JARVIS_HEADLESS="
if /i "%~1"=="--headless" set "JARVIS_HEADLESS=1"

REM ============================================================================
REM  Portable Ollama - Stop (Windows)
REM ============================================================================
REM  Stops and removes the portable-ollama container without going through
REM  the launcher menu. Models on disk are untouched either way.
REM ============================================================================

set "PORTABLE_ROOT=%~dp0"
set "PORTABLE_ROOT=%PORTABLE_ROOT:~0,-1%"
cd /d "%PORTABLE_ROOT%"

set "LOG_DIR=%PORTABLE_ROOT%\documents\logs"
if not exist "%LOG_DIR%" mkdir "%LOG_DIR%"
set "LOG_FILE=%LOG_DIR%\project_log.md"

where docker >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker was not found on this computer.
    if not defined JARVIS_HEADLESS pause
    exit /b 1
)

echo.
echo Stopping portable Ollama ...
docker compose -f docker-compose.yml down
if errorlevel 1 (
    echo [ERROR] docker compose down failed. See output above.
    if not defined JARVIS_HEADLESS pause
    exit /b 1
)

call :log "Container stopped (via stop.bat)"
echo.
echo [OK] Portable Ollama stopped. Models on disk are untouched.
if not defined JARVIS_HEADLESS pause
exit /b 0

:log
powershell -NoProfile -Command "$sgt=[System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId((Get-Date).ToUniversalTime(),'Singapore Standard Time'); Add-Content -Path '%LOG_FILE%' -Value ('- ' + $sgt.ToString('yyyy-MM-dd HH:mm:ss') + ' SGT - ' + '%~1')" 2>nul
exit /b
