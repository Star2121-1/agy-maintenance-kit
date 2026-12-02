#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

$Root = $PSScriptRoot
$AppDir = Join-Path $Root 'app'
$Exe = Join-Path $AppDir 'resources\bin\language_server.exe'
$Launcher = Join-Path $Root 'Start-Antigravity.ps1'
$Patcher = Join-Path $Root 'patch-language-server.py'
$BackupDir = Join-Path $Root 'backup'
$Version = ([version](Get-Item (Join-Path $AppDir 'Antigravity.exe')).VersionInfo.ProductVersion).ToString(3)
$Backup = Join-Path $BackupDir "language_server-$Version-original.exe"
$HostI18nDir = Join-Path $env:USERPROFILE '.gemini\antigravity\sidecar_data\usage-monitor\panel\data\host-i18n'
$PackDir = Join-Path $HostI18nDir 'packs'
$PackBackup = Join-Path $BackupDir 'host-i18n\zh-CN.json'
$Pack = Join-Path $PackDir 'zh-CN.json'

if (-not (Test-Path -LiteralPath $Exe)) { throw "language_server.exe not found: $Exe" }
if (-not (Test-Path -LiteralPath $Launcher)) { throw "launcher not found: $Launcher" }
if (-not (Test-Path -LiteralPath $Patcher)) { throw "patcher not found: $Patcher" }
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { throw 'python not found in PATH' }

Get-Process -Name Antigravity, language_server -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

& python $Patcher $Exe $Backup
if ($LASTEXITCODE -ne 0) { throw "language_server patch failed, exit code $LASTEXITCODE" }

New-Item -ItemType Directory -Force -Path $PackDir | Out-Null
if (-not (Test-Path -LiteralPath $Pack)) {
    if (-not (Test-Path -LiteralPath $PackBackup)) {
        throw "zh-CN pack backup not found: $PackBackup. Install usage-monitor, download the zh-CN pack, and copy it to this path."
    }
    Copy-Item -LiteralPath $PackBackup -Destination $Pack -Force
}

$NowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$State = [ordered]@{ schemaVersion = 1; locale = 'zh-CN'; depth = 'deep'; updatedAtMs = $NowMs }
$Meta = [ordered]@{
    'zh-CN' = [ordered]@{
        locale = 'zh-CN'
        name = 'Chinese (Simplified)'
        nativeName = '简体中文'
        version = '1.0.5'
        sha256 = 'eafe85eb13e5d22fc07c0b2682187e4268af2f360492b905c16a230f52990a1d'
        bytes = 605784
        downloadedAtMs = $NowMs
        source = 'local-backup'
    }
}
$Utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $HostI18nDir 'state.json'), ($State | ConvertTo-Json -Compress), $Utf8)
[IO.File]::WriteAllText((Join-Path $HostI18nDir 'installed-meta.json'), ($Meta | ConvertTo-Json -Depth 4), $Utf8)

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Launcher
Start-Sleep -Seconds 8

$Main = Get-CimInstance Win32_Process -Filter "Name='Antigravity.exe'" |
    Where-Object { $_.CommandLine -notmatch '--type=' } |
    Select-Object -First 1
if (-not $Main) { throw 'Antigravity did not start' }

Write-Host "Antigravity $Version patched, zh-CN restored, and restarted."
Write-Host "Backup: $Backup"
