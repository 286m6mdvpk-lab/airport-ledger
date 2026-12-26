$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$python = Join-Path $root '.venv-training\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $python)) {
    $python = 'python'
}

Push-Location $root
try {
    & $python 'tool\import_web_corrections.py'
    & $python 'tool\crop_form_fields.py'
    Write-Host '审核通过的现场修正已加入真实验证数据并完成固定字段裁剪。'
    Write-Host '下一步必须按训练流程重新生成 train/val/test，保留完全独立测试签单；准确率达标后才替换 web_pwa/public/models 并重新构建网页。'
} finally {
    Pop-Location
}
