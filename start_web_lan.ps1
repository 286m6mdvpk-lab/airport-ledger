param(
    [int]$Port = 8787
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$web = Join-Path $root 'web_pwa'
$server = Join-Path $root 'server'

$existing = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($existing) {
    Write-Host "服务已经在端口 $Port 运行，进程 $($existing.OwningProcess)"
} else {
    if (-not (Test-Path (Join-Path $web 'node_modules'))) {
        Push-Location $web
        try { npm install } finally { Pop-Location }
    }

    Push-Location $web
    try { npm run build } finally { Pop-Location }

    $env:LEDGER_PORT = "$Port"
    $process = Start-Process -FilePath 'D:\node\node.exe' `
        -ArgumentList 'server.mjs' `
        -WorkingDirectory $server `
        -WindowStyle Hidden `
        -PassThru `
        -RedirectStandardOutput (Join-Path $server 'server.log') `
        -RedirectStandardError (Join-Path $server 'server.err.log')
    Start-Sleep -Seconds 2
    Write-Host "网页服务已启动，进程 $($process.Id)"
}

$addresses = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
    Select-Object -ExpandProperty IPAddress -Unique
Write-Host "电脑访问：http://localhost:$Port"
foreach ($address in $addresses) {
    Write-Host "手机证书安装入口：http://${address}:$Port"
    Write-Host "手机离线网页 HTTPS：https://${address}:8443"
    Write-Host "手机完整教学/识别网页：https://${address}:8443/airport-ledger/"
}
Write-Host "管理员初始凭据：$server\data\initial-admin.txt"
