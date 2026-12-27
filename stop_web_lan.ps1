param([int]$Port = 8787)

$connection = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $connection) {
    Write-Host "No web service is listening on port $Port."
    exit 0
}

$process = Get-Process -Id $connection.OwningProcess -ErrorAction Stop
if ($process.ProcessName -ne 'node') {
    throw "Port $Port is not the project Node service: $($process.ProcessName)"
}
Stop-Process -Id $process.Id
Write-Host "Web service stopped."
