@echo off
rem Run dev on Windows: dev.cmd [-Fresh] [-Stop] [-ResetDb]  (see dev.ps1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0dev.ps1" %*
