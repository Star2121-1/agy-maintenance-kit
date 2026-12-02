#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

$Root = $PSScriptRoot
$ProxyDir = Join-Path $Root 'proxy'
$Bridge = Join-Path $Root 'steampp-port-bridge.js'
$PidFile = Join-Path $ProxyDir 'steampp-bridge.pid'
$LogFile = Join-Path $ProxyDir 'steampp-bridge.log'

New-Item -ItemType Directory -Force -Path $ProxyDir | Out-Null

function Test-LocalPort {
    param([int]$Port)
    $client = New-Object Net.Sockets.TcpClient
    try {
        $client.Connect('127.0.0.1', $Port)
        return $true
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

if (-not (Test-Path -LiteralPath $Bridge)) {
    throw "bridge script not found: $Bridge"
}

if (Test-LocalPort 443) {
    Write-Output '127.0.0.1:443 is already listening; bridge not needed.'
    return
}

if (-not (Test-LocalPort 444)) {
    Write-Output 'Steam++ is not listening on 127.0.0.1:444; nothing to bridge.'
    return
}

$existing = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'steampp-port-bridge\.js' }
if ($existing) {
    Write-Output 'Steam++ bridge is already running.'
    return
}

$p = Start-Process -FilePath 'node' -ArgumentList "`"$Bridge`"" -WindowStyle Hidden -PassThru
Set-Content -LiteralPath $PidFile -Value $p.Id -Encoding ASCII

for ($i = 0; $i -lt 20; $i++) {
    Start-Sleep -Milliseconds 250
    if (Test-LocalPort 443) {
        Write-Output "Steam++ bridge started: 127.0.0.1:443 -> 127.0.0.1:444 (pid=$($p.Id))"
        exit 0
    }
}

throw "Steam++ bridge failed to start; see $LogFile"
