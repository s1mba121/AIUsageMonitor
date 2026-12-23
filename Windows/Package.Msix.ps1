[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
$staging = $null
$bundleInput = $null
$priConfig = $null
try {
    $version = ([xml](Get-Content Directory.Build.props -Raw)).Project.PropertyGroup.Version
    if ($version -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?$') { throw 'Expected a numeric Windows version' }
    $parts = @($version.Split('.'))
    while ($parts.Count -lt 4) { $parts += '0' }
    if ($parts.Count -gt 4) { throw 'Windows package versions support at most four parts' }
    foreach ($part in $parts) {
        if ([uint32]$part -gt 65535) { throw 'Windows package version components must not exceed 65535' }
    }
    $manifestVersion = $parts -join '.'

    function Find-SdkTool([string]$name, [string]$hint) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command) { return $command.Source }
        $roots = @()
        if (${env:ProgramFiles(x86)}) { $roots += Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin' }
        if ($env:ProgramFiles) { $roots += Join-Path $env:ProgramFiles 'Windows Kits\10\bin' }
        foreach ($root in $roots) {
            if (!(Test-Path $root)) { continue }
            $sdkDirs = Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^10\.' } |
                Sort-Object { [version]$_.Name } -Descending
            foreach ($sdk in $sdkDirs) {
                foreach ($hostArch in 'x64','arm64','x86') {
                    $candidate = Join-Path $sdk.FullName "$hostArch\$name"
                    if (Test-Path $candidate) { return $candidate }
                }
            }
        }
        throw "$name was not found. $hint"
    }

    $dotnet = (Get-Command dotnet -ErrorAction Stop).Source
    $makeAppx = Find-SdkTool 'makeappx.exe' 'Install the Windows SDK.'
    $makePri = Find-SdkTool 'makepri.exe' 'Install the Windows SDK with resource tooling.'
    $out = Join-Path $PSScriptRoot 'artifacts/msix'
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    $bundleInput = Join-Path $out ".bundle-$([Guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Force -Path $bundleInput | Out-Null
    $packages = @()

    foreach ($rid in 'win-x64','win-arm64') {
        $arch = if ($rid -eq 'win-arm64') { 'arm64' } else { 'x64' }
        $staging = Join-Path $out ".stage-$arch-$([Guid]::NewGuid().ToString('N'))"
        New-Item -ItemType Directory -Force -Path $staging | Out-Null

        & $dotnet publish AIUsage.Windows/AIUsage.Windows.csproj -c Release -r $rid --self-contained true -p:DebugType=None -p:DebugSymbols=false -o $staging
        if ($LASTEXITCODE -ne 0) { throw "Publish failed for $rid" }
        & $dotnet publish AIUsage.Startup/AIUsage.Startup.csproj -c Release -r $rid --self-contained true -p:DebugType=None -p:DebugSymbols=false -o $staging
        if ($LASTEXITCODE -ne 0) { throw "Publish failed for the startup launcher ($rid)" }

        $required = 'AIUsage.exe','AIUsageStartup.exe','AI-Usage-LICENSE.txt','NOTICE.txt',
            'WPF-UI-LICENSE.txt','DotNet-LICENSE.txt','LobeIcons-LICENSE.txt'
        foreach ($file in $required) {
            if (!(Test-Path (Join-Path $staging $file))) { throw "Missing $file in the $rid publish output" }
        }
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'AIUsage.Windows\Assets') -Destination (Join-Path $staging 'Assets') -Recurse

        $manifest = New-Object System.Xml.XmlDocument
        $manifest.PreserveWhitespace = $true
        $manifest.Load((Join-Path $PSScriptRoot 'AIUsage.Windows\Package.appxmanifest'))
        $namespace = New-Object System.Xml.XmlNamespaceManager($manifest.NameTable)
        $namespace.AddNamespace('f', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
        $identity = $manifest.SelectSingleNode('/f:Package/f:Identity', $namespace)
        if ($null -eq $identity) { throw 'The package manifest has no Identity element' }
        $identity.SetAttribute('Version', $manifestVersion)
        $identity.SetAttribute('ProcessorArchitecture', $arch)
        $manifest.Save((Join-Path $staging 'AppxManifest.xml'))

        # Resource index for scale-qualified logos and target-size app icons.
        $priConfig = Join-Path $out ".priconfig-$arch-$([Guid]::NewGuid().ToString('N')).xml"
        & $makePri createconfig /cf $priConfig /dq en-US /pv 10.0.0 /o
        if ($LASTEXITCODE -ne 0) { throw "MakePri createconfig failed for $rid" }
        & $makePri new /pr $staging /cf $priConfig /of (Join-Path $staging 'resources.pri') /o
        if ($LASTEXITCODE -ne 0) { throw "MakePri resource indexing failed for $rid" }
        Remove-Item -LiteralPath $priConfig -Force
        $priConfig = $null
        if (!(Test-Path (Join-Path $staging 'resources.pri'))) { throw "Missing resources.pri for $rid" }

        $package = Join-Path $out "AI-Usage-$version-$arch.msix"
        & $makeAppx pack /d $staging /p $package /o
        if ($LASTEXITCODE -ne 0) { throw "MakeAppx pack failed for $rid" }
        $packages += $package
        Copy-Item -LiteralPath $package -Destination $bundleInput

        Remove-Item -LiteralPath $staging -Recurse -Force
        $staging = $null
    }

    $bundle = Join-Path $out "AI-Usage-$version.msixbundle"
    & $makeAppx bundle /d $bundleInput /p $bundle /o
    if ($LASTEXITCODE -ne 0) { throw 'MakeAppx bundle failed' }
    $outputs = @($bundle) + $packages
    $outputs | ForEach-Object {
        $name = Split-Path $_ -Leaf
        $hash = (Get-FileHash $_ -Algorithm SHA256).Hash.ToLowerInvariant()
        "$hash  $name"
    } | Set-Content (Join-Path $out 'SHA256SUMS.txt') -Encoding ascii
    $outputs | ForEach-Object { Write-Output $_ }
} finally {
    if ($priConfig -and (Test-Path $priConfig)) { Remove-Item -LiteralPath $priConfig -Force }
    if ($staging -and (Test-Path $staging)) { Remove-Item -LiteralPath $staging -Recurse -Force }
    if ($bundleInput -and (Test-Path $bundleInput)) { Remove-Item -LiteralPath $bundleInput -Recurse -Force }
    Pop-Location
}
