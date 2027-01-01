@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "OPENRC_VR_HANGAR="
set "OPENRC_TELEMETRY_DISABLE=1"
if not "%~2"=="" exit /b 2
if not "%~1"=="" if /i not "%~1"=="check" exit /b 2
pushd "%~dp0OpenRC" 2>nul || goto incomplete
if not exist "OpenRC Simulator VR.exe" goto missing
if /i not "%~1"=="check" goto menu
for %%F in ("VR Hangar.cmd" "Simulated Hangar.cmd" "VR Setup.cmd" "override.cfg"
    "app_state\vr_hangar.gd" "app_state\vr_hangar.tscn" "app_state\vr_hangar_actions.tres"
    "OpenRC Simulator VR.exe" "openrc_vr_exit.dll") do if not exist "%%~F" goto missing
call ".\VR Hangar.cmd" check >nul
if errorlevel 1 goto missing
call ".\Simulated Hangar.cmd" check >nul
if errorlevel 1 goto missing
goto checked

:menu
echo.
echo   OPENRC SIMULATOR     /     VR HANGAR 04
echo   --------------------------------------------------------
echo.
echo     1   Play with my headset     Active PC OpenXR runtime
echo     2   Try without a headset   Simulated view, muted
echo     3   Desktop and controls    Set up a radio or keyboard
echo.
echo     0   Exit
echo.
echo   Highly experimental. Headset behavior is unverified.
echo   Start seated. Stop if uncomfortable.
echo.
"%SystemRoot%\System32\choice.exe" /c 1230 /n /m "  Choose 1, 2, 3 or 0  "
if errorlevel 5 goto input_error
if errorlevel 4 goto done
if errorlevel 3 goto desktop
if errorlevel 2 goto simulated
if errorlevel 1 goto headset
goto done

:headset
if not exist "VR Hangar.cmd" goto mode_missing
call ".\VR Hangar.cmd"
goto result
:simulated
if not exist "Simulated Hangar.cmd" goto mode_missing
echo   Right-drag to look around. Shift-wheel leans. Home resets your view.
call ".\Simulated Hangar.cmd"
goto result
:desktop
if not exist "VR Setup.cmd" goto mode_missing
call ".\VR Setup.cmd"
:result
if errorlevel 1 goto failed
goto menu

:checked
echo OpenRC VR files found. No game launched.
:done
popd
exit /b 0

:input_error
echo Open the launcher in an interactive Windows desktop session.
popd
exit /b 1
:mode_missing
echo The selected shortcut is missing. Extract the full ZIP or try another mode.
goto menu
:failed
echo Launch failed. Check Quick Start.txt or choose 3 for desktop setup.
goto menu
:missing
popd
:incomplete
echo Use Extract All on the entire OpenRC VR ZIP before opening this file.
if /i not "%~1"=="check" pause
exit /b 1
