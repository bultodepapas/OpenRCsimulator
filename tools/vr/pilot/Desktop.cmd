@echo off
rem Both shortcuts use this profile. Never forward command-line arguments.
setlocal EnableExtensions DisableDelayedExpansion
if not "%~2"=="" exit /b 2
set "GAME=%~dp0OpenRC Simulator.exe"
set "BRIDGE=%~dp0openrc_vr_exit.dll"
set "PROFILE=%~dp0pilot-profile"
if /i "%~1"=="check" goto check
if not "%~1"=="" if /i not "%~1"=="headset" exit /b 2
cd /d "%~dp0" || goto folder_error
if not exist "%GAME%" goto missing
if /i "%~1"=="headset" if not exist "%BRIDGE%" goto missing
"%SystemRoot%\System32\whoami.exe" /groups | "%SystemRoot%\System32\findstr.exe" /L /C:"S-1-16-8192" >nul
if errorlevel 1 (
    echo Open the shortcut as a standard user without administrator privileges.
    goto failed
)
if exist "%PROFILE%\" (
    if not exist "%PROFILE%\.openrc-vr" goto folder_error
) else (
    mkdir "%PROFILE%" || goto folder_error
    type nul >"%PROFILE%\.openrc-vr" || goto folder_error
)
set "APPDATA=%PROFILE%"
set "LOCALAPPDATA=%PROFILE%"
set "TEMP=%PROFILE%"
set "TMP=%PROFILE%"
set "OPENRC_TELEMETRY_DISABLE=1"
set "OPENRC_DEBUG_BRIDGE="
set "OPENRC_VR_DEMO_LOOK="
set "SIMXR_DATA_DIR="
set "SIMXR_AUTOMATION_ONLY="
set "XR_RUNTIME_JSON="
if /i "%~1"=="headset" goto headset
"%GAME%"
if not "%ERRORLEVEL%"=="0" goto failed
exit /b 0

:headset
echo Highly experimental. Headset behavior is unverified. Stop if uncomfortable.
echo Using the active OpenXR runtime. Choose Desktop.cmd first to set up controls.
set "RUN=1"
:next_log
set "LOG=%PROFILE%\pilot-%RUN%.log"
if exist "%LOG%" (
    set /a "RUN+=1" >nul
    goto next_log
)
echo Log file is "%LOG%"
"%GAME%" --log-file "%LOG%" --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot
if "%ERRORLEVEL%"=="0" exit /b 0
echo Close the VR session and double-click Desktop.cmd to return to the normal menu.
goto failed

:check
if not exist "%GAME%" exit /b 1
if not exist "%BRIDGE%" exit /b 1
if not exist "%~dp0Experimental VR.cmd" exit /b 1
echo Both launchers, game and exit library found. No game launched.
exit /b 0

:folder_error
echo Cannot use pilot-profile. Extract the ZIP into a new writable local folder.
goto failed
:missing
echo Missing game or VR exit library. Extract the complete ZIP into a new folder.
:failed
echo See README.txt for recovery.
pause
exit /b 1
