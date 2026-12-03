@echo off
setlocal
if defined OPENRC_PYTHON goto configured
where py.exe >nul 2>&1
if errorlevel 1 goto python
py -3 "%~dp0godtest.py" %*
exit /b %errorlevel%
:python
python "%~dp0godtest.py" %*
exit /b %errorlevel%
:configured
"%OPENRC_PYTHON%" "%~dp0godtest.py" %*
exit /b %errorlevel%
