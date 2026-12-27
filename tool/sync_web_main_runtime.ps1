param(
  [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
$source = Join-Path $ProjectRoot 'build\web\main.dart.js'
$target = Join-Path $ProjectRoot 'cdn_runtime\main.dart.js'

if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
  throw "未找到 $source，请先执行 flutter build web --release --no-web-resources-cdn。"
}

Copy-Item -LiteralPath $source -Destination $target -Force
$sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$targetHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
if ($sourceHash -ne $targetHash) {
  throw 'main.dart.js 同步校验失败。'
}

Write-Output "已同步最终 Web 入口：$target"
