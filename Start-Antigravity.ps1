#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

$Root = $PSScriptRoot
$ProxyDir = Join-Path $Root 'proxy'
$LogFile = Join-Path $ProxyDir 'start.log'
$Agy = Join-Path $Root 'app\Antigravity.exe'
$Proxy = 'http://127.0.0.1:17897'
$SniProxy = Join-Path $Root 'sni-proxy.js'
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

New-Item -ItemType Directory -Force -Path $ProxyDir | Out-Null

function Write-Log {
    param([string]$Message)
    try {
        $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    } catch { }
}

function Show-Error {
    param([string]$Message)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show(
            $Message,
            'Antigravity start failed',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    } catch { }
}

function Ensure-SniHosts {
    $text = Get-Content -LiteralPath $HostsFile -Raw -ErrorAction SilentlyContinue
    if ($null -eq $text) { $text = '' }

    $complete = ($text -match '# antigravity-sni-proxy start') -and ($text -match '# antigravity-sni-proxy end')
    if ($complete) {
        foreach ($domain in $SniDomains) {
            if ($text -notmatch [regex]::Escape("127.0.0.2 $domain")) { $complete = $false; break }
        }
    }
    if ($complete) { return }

    $text = [regex]::Replace($text, '(?s)\r?\n?# antigravity-sni-proxy start.*?# antigravity-sni-proxy end\r?\n?', '')
    $block = "# antigravity-sni-proxy start`r`n" + (($SniDomains | ForEach-Object { "127.0.0.2 $_" }) -join "`r`n") + "`r`n# antigravity-sni-proxy end`r`n"
    $next = $text.TrimEnd() + "`r`n`r`n" + $block

    for ($i = 0; $i -lt 5; $i++) {
        try {
            [IO.File]::WriteAllText($HostsFile, $next, (New-Object Text.UTF8Encoding($false)))
            Write-Log 'SNI hosts updated'
            return
        } catch {
            Start-Sleep -Seconds 1
        }
    }
    throw 'hosts file is locked; retry in a few seconds'
}

function Start-SniProxy {
    $proc = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'sni-proxy\.js' }
    if ($proc) {
        Write-Log 'SNI proxy already running'
        return
    }

    Start-Process -FilePath 'node' -ArgumentList "`"$SniProxy`"" -WindowStyle Hidden -PassThru | Out-Null
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 250
        $proc = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -match 'sni-proxy\.js' }
        if ($proc) {
            Write-Log 'SNI proxy started'
            return
        }
    }
    throw 'SNI proxy failed to start; check port 443 and the local SOCKS5 port'
}

function Start-HostsGuard {
    $pidFile = Join-Path $ProxyDir 'hosts-guard.pid'
    if (Test-Path -LiteralPath $pidFile) {
        try {
            $oldPid = [int](Get-Content -LiteralPath $pidFile -Raw).Trim()
            $old = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
            if ($old -and $old.ProcessName -eq 'powershell') {
                Stop-Process -Id $oldPid -Force -ErrorAction SilentlyContinue
            }
        } catch { }
        Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    }

    $guard = Join-Path $Root 'hosts-guard.ps1'
    if (-not (Test-Path -LiteralPath $guard)) { return }
    $p = Start-Process -FilePath 'powershell.exe' `
        -ArgumentList @('-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', "`"$guard`"") `
        -WindowStyle Hidden -PassThru
    Set-Content -LiteralPath $pidFile -Value $p.Id -Encoding ASCII
    Write-Log "hosts guard started pid=$($p.Id)"
}

try {
    Write-Log '=== start requested ==='

    $starter = Join-Path $ProxyDir 'Start-Proxy.ps1'
    if (Test-Path -LiteralPath $starter) {
        & $starter
        Write-Log 'proxy starter completed'
    } else {
        Write-Log 'Start-Proxy.ps1 not found; assuming proxy is already listening'
    }

    Ensure-SniHosts
    Start-SniProxy

    $bridgeStarter = Join-Path $Root 'Start-SteamPP-Bridge.ps1'
    if (Test-Path -LiteralPath $bridgeStarter) {
        try {
            & $bridgeStarter | ForEach-Object { Write-Log $_ }
        } catch {
            Write-Log "Steam++ bridge: $_"
        }
    }

    Get-Process -ErrorAction SilentlyContinue -Name Antigravity, language_server | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    $env:HTTPS_PROXY = $Proxy
    $env:HTTP_PROXY = $Proxy
    $env:ALL_PROXY = $Proxy
    $env:NO_PROXY = 'localhost,127.0.0.1,::1'

    if (-not (Test-Path -LiteralPath $Agy)) { throw "Antigravity.exe not found: $Agy" }
    Write-Log "launching $Agy via $Proxy"
    Start-Process -FilePath $Agy -ArgumentList "--proxy-server=$Proxy", "--remote-debugging-port=0", "--lang=zh-CN", "--accept-lang=zh-CN,zh" -WorkingDirectory (Join-Path $Root 'app')

    Start-Sleep -Seconds 3
    $proc = Get-Process -ErrorAction SilentlyContinue -Name Antigravity
    if (-not $proc) { throw 'Antigravity did not start' }
    Write-Log "Antigravity running pid=$($proc.Id -join ',')"

    Start-HostsGuard

    $startRoot = Join-Path ([Environment]::GetFolderPath('Programs')) 'Antigravity.lnk'
    try {
        $ws = New-Object -ComObject WScript.Shell
        $sc = $ws.CreateShortcut($startRoot)
        $sc.TargetPath = 'powershell.exe'
        $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$Root\Start-Antigravity.ps1`""
        $sc.WorkingDirectory = $Root
        $sc.IconLocation = "$Agy,0"
        $sc.Save()
        Write-Log 'Start Menu shortcut updated'
    } catch {
        Write-Log "could not update Start Menu shortcut: $_"
    }
} catch {
    Write-Log "ERROR: $_"
    Show-Error "Start failed:`n$_`n`nSee:`n$LogFile"
    exit 1
}
