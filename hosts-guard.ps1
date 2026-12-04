#Requires -Version 5.1

$ErrorActionPreference = 'Continue'

$Root = $PSScriptRoot
$LogDir = Join-Path $Root 'proxy'
$LogFile = Join-Path $LogDir 'hosts-guard.log'
$HostsFile = 'C:\Windows\System32\drivers\etc\hosts'
$SniDomains = @(
    'aicode.googleapis.com',
    'daily-cloudcode-pa.googleapis.com',
    'cloudcode-pa.googleapis.com',
    'generativelanguage.googleapis.com',
    'oauth2.googleapis.com',
    'www.googleapis.com',
    'play.googleapis.com',
    'lh3.googleusercontent.com',
    'storage.googleapis.com'
)

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Write-Log {
    param([string]$Message)
    try {
        $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    } catch { }
}

function Get-Block {
    "# antigravity-sni-proxy start`r`n" +
        (($SniDomains | ForEach-Object { "127.0.0.2 $_" }) -join "`r`n") +
        "`r`n# antigravity-sni-proxy end`r`n"
}

function Backup-Hosts {
    $backupDir = Join-Path $LogDir 'hosts-backups'
    New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
    $backup = Join-Path $backupDir ('hosts-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.bak')
    [IO.File]::Copy($HostsFile, $backup, $true)
    Write-Log "hosts backup: $backup"
    return $backup
}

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

function Start-BridgeIfNeeded {
    $starter = Join-Path $Root 'Start-SteamPP-Bridge.ps1'
    if (-not (Test-Path -LiteralPath $starter)) { return }
    if (Test-LocalPort 443) { return }
    if (-not (Test-LocalPort 444)) { return }
    try {
        & $starter | ForEach-Object { Write-Log $_ }
    } catch {
        Write-Log "Steam++ bridge: $_"
    }
}

$block = Get-Block
$idle = 0

while ($true) {
    if (-not (Get-Process -Name Antigravity -ErrorAction SilentlyContinue)) {
        $idle++
        if ($idle -ge 6) { break }
        Start-Sleep -Seconds 5
        continue
    }
    $idle = 0

    try {
        $text = [IO.File]::ReadAllText($HostsFile)
        $complete = ($text -match '# antigravity-sni-proxy start') -and ($text -match '# antigravity-sni-proxy end')
        if ($complete) {
            foreach ($domain in $SniDomains) {
                if ($text -notmatch [regex]::Escape("127.0.0.2 $domain")) { $complete = $false; break }
            }
        }
        if (-not $complete) {
            $text = [regex]::Replace($text, '(?s)\r?\n?# antigravity-sni-proxy start.*?# antigravity-sni-proxy end\r?\n?', '')
            $next = $text.TrimEnd() + "`r`n`r`n" + $block
            $backup = Backup-Hosts
            $encoding = New-Object Text.UTF8Encoding($false)
            [IO.File]::WriteAllText($HostsFile, $next, $encoding)
            if ([IO.File]::ReadAllText($HostsFile, $encoding) -ne $next) {
                [IO.File]::Copy($backup, $HostsFile, $true)
                throw 'hosts read-back mismatch; restored from backup'
            }
            Write-Log 'hosts block restored'
        }
    } catch {
        Write-Log "hosts update failed: $($_.Exception.Message)"
    }

    Start-BridgeIfNeeded
    Start-Sleep -Seconds 5
}
