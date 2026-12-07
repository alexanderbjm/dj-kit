@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\setup.ps1" -Stop
ping -n 4 127.0.0.1 >nul
