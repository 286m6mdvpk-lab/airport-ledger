param(
    [int]$Port = 8790
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$preview = Join-Path $root 'preview\friday_web_build'

if (-not (Test-Path (Join-Path $preview 'index.html'))) {
    throw "未找到 Friday 预览包。请先在项目根目录运行：flutter build web --release --dart-define=FRIDAY_PREVIEW=true --base-href / --output preview/friday_web_build"
}

$existing = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $existing) {
    Start-Process -FilePath 'py.exe' `
        -ArgumentList @('-m', 'http.server', "$Port", '--bind', '127.0.0.1', '--directory', $preview) `
        -WindowStyle Hidden
    Start-Sleep -Seconds 1
}

$url = "http://127.0.0.1:$Port/"
Write-Host "Friday 电脑预览：$url"
Start-Process $url
