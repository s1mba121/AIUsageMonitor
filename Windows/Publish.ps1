param([ValidateSet("win-x64", "win-arm64")] [string] $Runtime = "win-x64")
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $out = Join-Path $PSScriptRoot "artifacts/AI-Usage-$Runtime"
    $staging = "$out-$([Guid]::NewGuid().ToString('N'))"
    dotnet publish AIUsage.Windows -c Release -r $Runtime --self-contained true -p:DebugType=None -o $staging
    if ($LASTEXITCODE -ne 0) { throw "Publish failed" }
    foreach ($notice in 'AI-Usage-LICENSE.txt','NOTICE.txt','WPF-UI-LICENSE.txt','DotNet-LICENSE.txt','LobeIcons-LICENSE.txt') {
        if (!(Test-Path "$staging/$notice")) { throw "Missing $notice" }
    }
    Compress-Archive "$staging/*" "$out.zip" -Force
    $sum = (Get-FileHash "$out.zip" -Algorithm SHA256).Hash.ToLowerInvariant()
    "$sum  AI-Usage-$Runtime.zip" | Set-Content "$out.zip.sha256" -Encoding ASCII
    Remove-Item -LiteralPath $staging -Recurse -Force
    Write-Output "$out.zip"
} finally {
    Pop-Location
}
