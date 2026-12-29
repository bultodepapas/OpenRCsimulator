@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not "%~2"=="" exit /b 2
if not exist "%~dp0Desktop.cmd" (
    echo Missing Desktop.cmd. Extract the complete ZIP into a new folder.
    if /i not "%~1"=="check" pause
    exit /b 1
)
if /i "%~1"=="check" goto check
if not "%~1"=="" exit /b 2
rem Transfer control to the shared launcher without a second argument expansion.
"%~dp0Desktop.cmd" headset

:check
"%~dp0Desktop.cmd" check
