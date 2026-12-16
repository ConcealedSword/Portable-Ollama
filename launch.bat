@echo off
setlocal enabledelayedexpansion
set "JARVIS_HEADLESS="
if /i "%~1"=="--headless" set "JARVIS_HEADLESS=1"

REM ============================================================================
REM  Portable Ollama - Docker Launcher (Windows)
REM ============================================================================
REM  Double-click this file (or run it from a terminal) from anywhere on the
REM  drive. Models, config, and logs stay inside this folder so the whole
REM  thing can be moved to another PC and reused without re-downloading.
REM
REM  Requirement: Docker Desktop must already be installed and running on the
REM  host machine (Docker itself is not portable - it needs OS-level drivers).
REM ============================================================================

set "PORTABLE_ROOT=%~dp0"
set "PORTABLE_ROOT=%PORTABLE_ROOT:~0,-1%"
cd /d "%PORTABLE_ROOT%"

set "LOG_DIR=%PORTABLE_ROOT%\documents\logs"
if not exist "%LOG_DIR%" mkdir "%LOG_DIR%"
set "LOG_FILE=%LOG_DIR%\project_log.md"
set "MODELS_FILE=%PORTABLE_ROOT%\documents\current_models.md"
set "MODELS_SCRIPT=%PORTABLE_ROOT%\scripts\manage_models.ps1"

REM ---------------------------------------------------------------------------
REM Load .env defaults (only used for display; docker compose reads .env itself)
REM ---------------------------------------------------------------------------
set "OLLAMA_PORT=11500"
set "OLLAMA_CONTAINER_NAME=portable-ollama"
set "DEFAULT_MODEL="
if exist "%PORTABLE_ROOT%\.env" (
    for /f "usebackq tokens=1,2 delims==" %%a in ("%PORTABLE_ROOT%\.env") do (
        set "line=%%a"
        if not "!line:~0,1!"=="#" (
            if "%%a"=="OLLAMA_PORT" set "OLLAMA_PORT=%%b"
            if "%%a"=="OLLAMA_CONTAINER_NAME" set "OLLAMA_CONTAINER_NAME=%%b"
            if "%%a"=="DEFAULT_MODEL" set "DEFAULT_MODEL=%%b"
        )
    )
)

REM ---------------------------------------------------------------------------
REM ANSI colors
REM ---------------------------------------------------------------------------
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "RESET=%ESC%[0m"
set "BOLD=%ESC%[1m"
set "DIM=%ESC%[2m"
set "CYAN=%ESC%[36m"
set "BRIGHT_CYAN=%ESC%[96m"
set "GREEN=%ESC%[32m"
set "BRIGHT_GREEN=%ESC%[92m"
set "YELLOW=%ESC%[33m"
set "BRIGHT_YELLOW=%ESC%[93m"
set "RED=%ESC%[31m"
set "BRIGHT_RED=%ESC%[91m"
set "WHITE=%ESC%[37m"
set "BRIGHT_WHITE=%ESC%[97m"
set "GRAY=%ESC%[90m"

REM ---------------------------------------------------------------------------
REM Pre-flight: Docker must be installed and the daemon must be reachable
REM ---------------------------------------------------------------------------
where docker >nul 2>&1
if errorlevel 1 (
    echo.
    echo %BRIGHT_RED%[ERROR]%RESET% Docker was not found on this computer.
    echo         Install Docker Desktop first: https://www.docker.com/products/docker-desktop
    echo         Everything else in this folder is portable - only Docker itself
    echo         needs to be installed on each host machine.
    if not defined JARVIS_HEADLESS pause
    exit /b 1
)

docker info >nul 2>&1
if errorlevel 1 (
    echo.
    echo %BRIGHT_YELLOW%[WARN]%RESET% Docker is installed but the daemon is not responding.
    echo        Please start Docker Desktop and wait for it to finish loading, then re-run this script.
    if not defined JARVIS_HEADLESS pause
    exit /b 1
)

REM ---------------------------------------------------------------------------
REM GPU detection - NVIDIA only (Vulkan/AMD passthrough on Windows containers
REM is not reliable yet, so we default to CPU for anything else).
REM ---------------------------------------------------------------------------
set "COMPOSE_FILES=-f docker-compose.yml"
set "GPU_MODE=CPU"
where nvidia-smi >nul 2>&1
if not errorlevel 1 (
    set "COMPOSE_FILES=%COMPOSE_FILES% -f docker-compose.gpu.yml"
    set "GPU_MODE=NVIDIA GPU"
)

call :log "Launcher started (GPU_MODE=%GPU_MODE%)"

REM ---------------------------------------------------------------------------
REM Bring the container up (idempotent - safe to run every time)
REM ---------------------------------------------------------------------------
echo.
echo %CYAN%Starting portable Ollama (%GPU_MODE%) ...%RESET%
if exist "%~dp0..\docker-images\ensure-images.bat" (
    call "%~dp0..\docker-images\ensure-images.bat" ollama/ollama:latest
    if errorlevel 1 (
        echo A required Docker image could not be loaded or downloaded. See messages above.
        if not defined JARVIS_HEADLESS pause
        exit /b 1
    )
)
docker compose %COMPOSE_FILES% up -d
if errorlevel 1 (
    echo %BRIGHT_RED%[ERROR]%RESET% docker compose failed to start the container. See output above.
    echo If M: was unmounted and re-mounted while Docker was running, restart Docker Desktop to refresh its drive mount.
    call :log "docker compose up failed"
    if not defined JARVIS_HEADLESS pause
    exit /b 1
)

REM ---------------------------------------------------------------------------
REM Wait for the API to answer
REM ---------------------------------------------------------------------------
echo %CYAN%Waiting for Ollama to become ready on port %OLLAMA_PORT% ...%RESET%
set "READY=0"
for /l %%i in (1,1,30) do (
    if "!READY!"=="0" (
        curl -s -o nul -w "%%{http_code}" http://localhost:%OLLAMA_PORT%/api/tags 2>nul | findstr /R "200" >nul
        if not errorlevel 1 set "READY=1"
        if "!READY!"=="0" powershell -NoProfile -Command "Start-Sleep -Seconds 1"
    )
)
if "!READY!"=="1" (
    echo %BRIGHT_GREEN%[OK]%RESET% Ollama is up at http://localhost:%OLLAMA_PORT%
    call :log "Ollama ready on port %OLLAMA_PORT%"
) else (
    echo %BRIGHT_YELLOW%[WARN]%RESET% Ollama could not read its model list. If M: was remounted, restart Docker Desktop and try again.
    call :log "Ollama did not respond within 30s"
)

REM ---------------------------------------------------------------------------
REM Auto-install any model listed in documents\current_models.md but not yet
REM present (first run seeds the file from DEFAULT_MODEL if it doesn't exist).
REM ---------------------------------------------------------------------------
if "!READY!"=="0" (
    if defined JARVIS_HEADLESS exit /b 1
    goto :show_menu
)
powershell -NoProfile -File "%MODELS_SCRIPT%" -Action init -ModelsFile "%MODELS_FILE%" -DefaultModel "%DEFAULT_MODEL%"
echo.
echo %CYAN%Checking documents\current_models.md for missing models ...%RESET%
powershell -NoProfile -File "%MODELS_SCRIPT%" -Action sync -Container %OLLAMA_CONTAINER_NAME% -ModelsFile "%MODELS_FILE%" -LogFile "%LOG_FILE%"

if defined JARVIS_HEADLESS (
    if "!READY!"=="1" exit /b 0
    exit /b 1
)
goto :show_menu

REM ---------------------------------------------------------------------------
REM Main Menu
REM ---------------------------------------------------------------------------
:show_menu
echo.
echo %BRIGHT_CYAN%----------------------------------------------------------------%RESET%
echo %BOLD%%BRIGHT_WHITE%                  PORTABLE OLLAMA LAUNCHER%RESET%
echo %DIM%%GRAY%              Docker-based, models stored on this drive%RESET%
echo %BRIGHT_CYAN%----------------------------------------------------------------%RESET%
echo.
echo  %DIM%Endpoint%RESET%  %WHITE%http://localhost:%OLLAMA_PORT%%RESET%
echo  %DIM%Mode%RESET%      %WHITE%%GPU_MODE%%RESET%
echo.
echo %BRIGHT_CYAN%----------------------------------------------------------------%RESET%
echo.
echo  %BRIGHT_YELLOW%[1]%RESET%  %WHITE%Pull a model%RESET%
echo  %BRIGHT_YELLOW%[2]%RESET%  %WHITE%List installed models%RESET%
echo  %BRIGHT_YELLOW%[3]%RESET%  %WHITE%Chat with a model (terminal)%RESET%
echo  %BRIGHT_YELLOW%[4]%RESET%  %WHITE%Remove a model%RESET%
echo  %BRIGHT_YELLOW%[5]%RESET%  %WHITE%Restart container%RESET%
echo  %BRIGHT_YELLOW%[6]%RESET%  %WHITE%View logs%RESET%
echo  %BRIGHT_YELLOW%[7]%RESET%  %WHITE%Stop container%RESET%
echo  %BRIGHT_YELLOW%[8]%RESET%  %GRAY%Exit%RESET%
echo.
echo %BRIGHT_CYAN%----------------------------------------------------------------%RESET%
echo.
echo %BRIGHT_CYAN%Select option:%RESET% & choice /C 12345678 /N
if errorlevel 8 goto :menu_exit
if errorlevel 7 goto :menu_stop
if errorlevel 6 goto :menu_logs
if errorlevel 5 goto :menu_restart
if errorlevel 4 goto :menu_remove
if errorlevel 3 goto :menu_chat
if errorlevel 2 goto :menu_list
if errorlevel 1 goto :menu_pull
goto :show_menu

:menu_pull
echo.
set /p "MODEL_NAME=Model to pull (e.g. llama3.2, qwen2.5, mistral): "
if not "%MODEL_NAME%"=="" (
    docker exec %OLLAMA_CONTAINER_NAME% ollama pull %MODEL_NAME%
    if not errorlevel 1 (
        call :log "Pulled model %MODEL_NAME%"
        powershell -NoProfile -File "%MODELS_SCRIPT%" -Action add -Model "%MODEL_NAME%" -ModelsFile "%MODELS_FILE%"
    )
)
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_list
echo.
docker exec %OLLAMA_CONTAINER_NAME% ollama list
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_chat
echo.
set /p "MODEL_NAME=Model to chat with: "
if not "%MODEL_NAME%"=="" (
    docker exec -it %OLLAMA_CONTAINER_NAME% ollama run %MODEL_NAME%
)
goto :show_menu

:menu_remove
echo.
set /p "MODEL_NAME=Model to remove: "
if not "%MODEL_NAME%"=="" (
    docker exec %OLLAMA_CONTAINER_NAME% ollama rm %MODEL_NAME%
    if not errorlevel 1 (
        call :log "Removed model %MODEL_NAME%"
        powershell -NoProfile -File "%MODELS_SCRIPT%" -Action remove -Model "%MODEL_NAME%" -ModelsFile "%MODELS_FILE%"
    )
)
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_restart
echo.
docker compose %COMPOSE_FILES% restart
call :log "Container restarted"
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_logs
echo.
if not exist "%PORTABLE_ROOT%\logs" mkdir "%PORTABLE_ROOT%\logs"
powershell -NoProfile -Command "$sgt=[System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId((Get-Date).ToUniversalTime(),'Singapore Standard Time'); Add-Content -Path '%PORTABLE_ROOT%\logs\ollama.log' -Value ('===== ' + $sgt.ToString('yyyy-MM-dd HH:mm:ss') + ' SGT =====')" 2>nul
docker logs %OLLAMA_CONTAINER_NAME% >> "%PORTABLE_ROOT%\logs\ollama.log" 2>&1
echo %CYAN%Container log appended to logs\ollama.log (full history kept across runs)%RESET%
echo.
REM Raw docker output can contain ANSI cursor/progress-bar escape codes that
REM crash cmd.exe's console when printed directly - strip them before display.
powershell -NoProfile -Command "$esc=[char]27; (Get-Content -Path '%PORTABLE_ROOT%\logs\ollama.log' -Tail 50) -replace ($esc+'\[[0-9;]*[a-zA-Z]'),''"
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_stop
echo.
docker compose %COMPOSE_FILES% down
call :log "Container stopped"
if not defined JARVIS_HEADLESS pause
goto :show_menu

:menu_exit
echo.
echo %GRAY%Container keeps running in the background. Use option [7] to stop it.%RESET%
echo %GRAY%Goodbye!%RESET%
echo.
exit /b

REM ---------------------------------------------------------------------------
REM Helper: append a timestamped (SGT) line to the project log
REM ---------------------------------------------------------------------------
:log
powershell -NoProfile -Command "$sgt=[System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId((Get-Date).ToUniversalTime(),'Singapore Standard Time'); Add-Content -Path '%LOG_FILE%' -Value ('- ' + $sgt.ToString('yyyy-MM-dd HH:mm:ss') + ' SGT - ' + '%~1')" 2>nul
exit /b
