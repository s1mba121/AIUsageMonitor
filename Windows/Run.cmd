@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "mode="
if /i "%~1"=="--demo" set "mode=--demo"
if /i "%~1"=="--smoke-test" set "mode=--smoke-test"
if not exist "AIUsage.Windows\AIUsage.Windows.csproj" (
    echo Extract the entire ZIP before starting AI Usage.
    goto failed
)

set "host="
set "fallback="
for %%D in (dotnet.exe) do set "onPath=%%~$PATH:D"
for %%D in (
    "%ProgramW6432%\dotnet\dotnet.exe"
    "%ProgramFiles%\dotnet\dotnet.exe"
    "%DOTNET_ROOT%\dotnet.exe"
    "%USERPROFILE%\.dotnet\dotnet.exe"
    "%LOCALAPPDATA%\Microsoft\dotnet\dotnet.exe"
    "%ProgramFiles%\dotnet\x64\dotnet.exe"
    "%onPath%"
    "%ProgramFiles(x86)%\dotnet\dotnet.exe"
) do if not "%%~D"=="" if not "%%~D"=="\dotnet\dotnet.exe" if not "%%~D"=="\dotnet.exe" if exist "%%~D" (
    if not defined fallback set "fallback=%%~fD"
    for /d %%S in ("%%~dpDsdk\10.*") do if exist "%%~fS\dotnet.dll" (
        set "host=%%~fD"
        goto launch
    )
)
set "host=%fallback%"
if not defined host (
    echo No dotnet.exe found. Check the Windows SDK installation directory and PATH.
    goto failed
)

:launch
echo Using "%host%"
for %%D in ("%host%") do set "PATH=%%~dpD;%PATH%"
"%host%" --list-sdks
"%host%" run --project AIUsage.Windows\AIUsage.Windows.csproj -c Release -- %mode%
if errorlevel 1 goto failed
popd
exit /b 0

:failed
echo AI Usage failed to start. See the diagnostic output above.
popd
if not defined CI pause
exit /b 1
