@echo off
title Claude Remote Control
cd /d "%~dp0"
if errorlevel 1 goto failed

rem Look for claude on PATH only, never in this folder, where sessions can create files.
set "PATH=%PATH%;%USERPROFILE%\.local\bin"
set "RC_CLI="
for %%I in (claude.exe claude.cmd) do if not defined RC_CLI set "RC_CLI=%%~$PATH:I"
if not defined RC_CLI (
  echo Claude Code was not found. Install it: https://code.claude.com/docs/en/setup
  goto failed
)

call "%RC_CLI%" remote-control --name "{{NAME}}"
if not "%errorlevel%"=="0" goto failed
exit /b 0

:failed
echo.
echo Claude Remote Control stopped with an error. See the message above.
pause
exit /b 1
