@echo off
setlocal
cd /d "%~dp0"
where dotnet >nul 2>nul || goto :sdk
dotnet --list-sdks | findstr /b /c:"10." >nul || goto :sdk
dotnet run --project AIUsage.Windows -c Release -- --demo
if errorlevel 1 pause
exit /b
:sdk
echo Install the .NET 10 SDK from https://dotnet.microsoft.com/download/dotnet/10.0
pause
exit /b 1
