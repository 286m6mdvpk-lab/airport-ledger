param([int]$Port = 8787)

$connection = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $connection) {
    Write-Host "端口 $Port 当前没有网页服务。"
    exit 0
}

$process = Get-Process -Id $connection.OwningProcess -ErrorAction Stop
if ($process.ProcessName -ne 'node') {
    throw "端口 $Port 的进程不是本项目 Node 服务：$($process.ProcessName)"
}
Stop-Process -Id $process.Id
Write-Host "网页服务已停止。"
