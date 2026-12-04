#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

$Settings = Join-Path $env:LOCALAPPDATA 'Steam++\Plugins\Accelerator\Settings\ProxySettings.json'
if (-not (Test-Path -LiteralPath $Settings)) {
    throw "Steam++ ProxySettings.json not found: $Settings"
}

Get-Process -Name 'Steam++', 'Steam++.Accelerator' -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

$backup = "$Settings.bak-antigravity"
if (Test-Path -LiteralPath $backup) {
    $backup = "$Settings.bak-antigravity-" + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
}
Copy-Item -LiteralPath $Settings -Destination $backup -Force

$text = Get-Content -LiteralPath $Settings -Raw -Encoding UTF8
if ($text -notmatch '"SystemProxyIp":\s*"[^"]*"') {
    throw 'SystemProxyIp not found in Steam++ settings'
}
try {
    $null = $text | ConvertFrom-Json
} catch {
    throw "Steam++ settings is not valid JSON; refusing to write: $($_.Exception.Message)"
}

$next = $text -replace '"SystemProxyIp":\s*"[^"]*"', '"SystemProxyIp": "127.0.0.1"'
try {
    $null = $next | ConvertFrom-Json
} catch {
    throw "modified Steam++ settings is not valid JSON; refusing to write: $($_.Exception.Message)"
}
[IO.File]::WriteAllText($Settings, $next, (New-Object Text.UTF8Encoding($false)))

Write-Output "Backup: $backup"
Write-Output 'Steam++ SystemProxyIp = 127.0.0.1'
Write-Output 'SNI relay listens on 127.0.0.2:443; both can coexist.'
Write-Output 'Start Steam++, enable acceleration, then start Antigravity.'
Write-Output 'If Steam++ listens on 444 instead of 443, run Start-SteamPP-Bridge.ps1.'
