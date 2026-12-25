@echo off
rem Run dev on Windows (no Docker): dev.cmd [-Fresh] [-ImportData]  (see dev.ps1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0dev.ps1" %*
