@echo off
setlocal
cd /d "%~dp0"
dotnet run --project AIUsage.Windows -c Release
if errorlevel 1 pause
