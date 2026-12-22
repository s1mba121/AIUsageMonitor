[CmdletBinding()]
param([switch]$TestInstall)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $version = ([xml](Get-Content Directory.Build.props -Raw)).Project.PropertyGroup.Version
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected a numeric Windows version' }
    $compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
    if (!(Test-Path $compiler)) { $compiler = (Get-Command ISCC.exe -ErrorAction Stop).Source }
    $files = @()
    foreach ($rid in 'win-x64','win-arm64') {
        $arch = if ($rid -eq 'win-arm64') { 'arm64' } else { 'x64os' }
        ./Publish.ps1 $rid
        $zip = "AI-Usage-$rid.zip"
        $setup = "AI-Usage-$version-$rid-Setup.exe"
        $source = Join-Path $PSScriptRoot "artifacts/stage-$([guid]::NewGuid())"
        try {
            Expand-Archive "artifacts/$zip" $source
            if (!(Test-Path "$source/AIUsage.exe")) { throw 'Missing app executable' }
            & $compiler /Qp "/DAppVersion=$version" "/DRuntime=$rid" "/DArchitecture=$arch" "/DPayloadDir=$source" Setup.iss
            if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed for $rid" }
        } finally {
            if (Test-Path $source) { Remove-Item -Recurse -Force -LiteralPath $source }
        }
        $files += $setup, $zip
        if ($TestInstall -and $rid -eq 'win-x64') {
            if (!$env:RUNNER_TEMP) { throw 'Install test requires a clean CI runner' }
            $dir = Join-Path $env:RUNNER_TEMP "install test $([guid]::NewGuid())"
            $install = Start-Process "artifacts/$setup" -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=`"$dir`"" -Wait -PassThru
            if ($install.ExitCode -ne 0) { throw 'Installation failed' }
            try {
                $demo = Start-Process "$dir/AIUsage.exe" -ArgumentList '--smoke-test' -Wait -PassThru
                if ($demo.ExitCode -ne 0) { throw 'Installed app smoke test failed' }
            } finally {
                $remove = Start-Process "$dir/unins000.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
                if ($remove.ExitCode -ne 0 -or (Test-Path "$dir/AIUsage.exe")) { throw 'Uninstall failed' }
            }
        }
    }
    $files | ForEach-Object {
        $hash = (Get-FileHash "artifacts/$_" -Algorithm SHA256).Hash.ToLowerInvariant()
        "$hash  $_"
    } | Set-Content artifacts/SHA256SUMS.txt -Encoding ascii
} finally {
    Pop-Location
}
