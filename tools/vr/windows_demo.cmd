@echo off
rem Private DEVIL demo. Launch the verified Windows build beside this file.
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "GAME=%~dp0OpenRC Simulator.exe"
set "PROFILE=%~dp0pilot-profile"
set "RUNTIME=D:\OpenRC\tools\vr\OpenXR-Simulator-v1.7.1-windows"
if not exist "%GAME%" goto missing
if not exist "%~dp0openrc_vr_exit.dll" goto missing
if not "%~2"=="" goto usage
if /i "%~1"=="check" goto check
if /i "%~1"=="desktop" goto prepare
if /i "%~1"=="headset" goto standard
if not "%~1"=="" goto usage
:check
if not exist "%RUNTIME%\openxr_simulator.json" goto missing
if not exist "%RUNTIME%\openxr_simulator.dll" goto missing
if /i "%~1"=="check" (
    echo Game, exit DLL and simulator files found. No launch requested.
    exit /b 0
)
:standard
rem The OpenXR loader can ignore an override in an elevated process.
"%SystemRoot%\System32\whoami.exe" /groups | "%SystemRoot%\System32\findstr.exe" /L /C:"S-1-16-8192" >nul
if errorlevel 1 (
    echo Start this demo from a standard, non-elevated desktop.
    goto failed
)
:prepare
if exist "%PROFILE%\" (
    if not exist "%PROFILE%\.openrc-vr" goto conflict
) else (
    mkdir "%PROFILE%" || goto failed
    type nul >"%PROFILE%\.openrc-vr" || goto failed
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
if /i "%~1"=="desktop" (
    "%GAME%"
    if errorlevel 1 goto failed
    exit /b 0
)
if /i "%~1"=="headset" (
    echo Highly experimental. Headset behavior unverified. Using your active OpenXR runtime.
    echo Use desktop mode first to configure a transmitter. Stop if uncomfortable.
    "%GAME%" --log-file "%PROFILE%\pilot.log" --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot
    if errorlevel 1 goto failed
    exit /b 0
)
set "XR_RUNTIME_JSON=%RUNTIME%\openxr_simulator.json"
set "SIMXR_DATA_DIR=%PROFILE%\simulator"
set "SIMXR_AUTOMATION_ONLY=1"
set "OPENRC_VR_DEMO_LOOK=1"
set "OPENRC_SCENE_DETAIL=low"
set "OPENRC_NATURAL_LIGHT=off"
set "OPENRC_SCENERY=off"
set "OPENRC_RUNWAY_MEADOW=off"
set "OPENRC_LAKE_LIFE=0"
set "OPENRC_SCENERY_BIRDS=off"
set "OPENRC_SCENERY_AUDIO=off"
if not exist "%SIMXR_DATA_DIR%\" (
    mkdir "%SIMXR_DATA_DIR%" || goto failed
)
if not exist "%SIMXR_DATA_DIR%\settings.json" (
    >"%SIMXR_DATA_DIR%\settings.json" echo {"headset_profile":"quest3","ipd_mm":64,"render_width":640,"render_height":704}
)
echo Simulated headset. Right-drag to look, wheel to lean, Home to reset.
echo Press Enter to fly and Esc to pause.
"%GAME%" --audio-driver Dummy --resolution 1920x1080 --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot
if errorlevel 1 goto failed
exit /b 0
:missing
echo Missing OpenRC game, exit DLL or simulator files. Use the complete DEVIL build.
if /i "%~1"=="check" exit /b 1
goto failed
:conflict
echo Existing pilot-profile folder is not an OpenRC VR profile. No changes made.
:failed
echo Run windows_demo.cmd desktop for the ordinary menu.
pause
exit /b 1
:usage
echo Usage: windows_demo.cmd [desktop^|headset^|check]
exit /b 2
