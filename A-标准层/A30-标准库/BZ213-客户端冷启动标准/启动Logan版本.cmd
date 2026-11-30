@echo off
chcp 65001 >nul
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Logan-Activate.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Logan-Activate.ps1" -LoganRoot "%~1"
)
pause
