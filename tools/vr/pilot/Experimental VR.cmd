@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not "%~2"=="" exit /b 2
if not exist "%~dp0VR Setup.cmd" (
    echo Missing VR Setup.cmd. Extract the complete ZIP into a new folder.
    if /i not "%~1"=="check" pause
    exit /b 1
)
if /i "%~1"=="check" goto check
if not "%~1"=="" exit /b 2
rem Transfer control to the shared launcher without a second argument expansion.
"%~dp0VR Setup.cmd" headset

:check
"%~dp0VR Setup.cmd" check
