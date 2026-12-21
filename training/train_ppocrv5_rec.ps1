param(
    [Parameter(Mandatory = $true)][string]$PaddleOCRDir,
    [Parameter(Mandatory = $true)][string]$PretrainedModel,
    [int]$Epochs = 60
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$labels = Join-Path $root 'dataset\form_ocr\labels\labels.jsonl'
$trainLabels = Join-Path $root 'dataset\form_ocr\train\labels.jsonl'
$testLabels = Join-Path $root 'dataset\form_ocr\test\labels.jsonl'

function Count-Jsonl([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return 0 }
    return @(Get-Content -LiteralPath $path -Encoding UTF8 | Where-Object { $_.Trim().Length -gt 0 }).Count
}

$verified = @(Get-Content -LiteralPath $labels -Encoding UTF8 | Where-Object {
    $_.Trim().Length -gt 0 -and ($_ | ConvertFrom-Json).verified -eq $true
}).Count
$trainCount = Count-Jsonl $trainLabels
$testCount = Count-Jsonl $testLabels

if ($trainCount -lt 150 -or $testCount -lt 20) {
    throw "数据量不足：verified=$verified, train=$trainCount, test=$testCount。至少需要 train>=150 且 test>=20；当前禁止启动训练或覆盖线上模型。"
}

if (-not (Test-Path -LiteralPath (Join-Path $PaddleOCRDir 'tools\train.py'))) {
    throw "PaddleOCR 目录无效：$PaddleOCRDir"
}
if (-not (Test-Path -LiteralPath $PretrainedModel)) {
    throw "PP-OCRv5 预训练模型不存在：$PretrainedModel"
}

$python = 'python'
$config = Join-Path $PaddleOCRDir 'configs\rec\PP-OCRv5\PP-OCRv5_mobile_rec.yml'
if (-not (Test-Path -LiteralPath $config)) {
    throw "未找到官方 PP-OCRv5 Mobile 识别配置：$config"
}

$saveDir = Join-Path $root 'training\output\ppocrv5_rec_finetune'
& $python (Join-Path $PaddleOCRDir 'tools\train.py') `
    -c $config `
    -o "Global.pretrained_model=$PretrainedModel" `
    -o "Global.save_model_dir=$saveDir" `
    -o "Global.epoch_num=$Epochs" `
    -o "Global.use_gpu=True" `
    -o "Train.dataset.data_dir=$root\dataset\form_ocr" `
    -o "Train.dataset.label_file_list=[$trainLabels]" `
    -o "Eval.dataset.data_dir=$root\dataset\form_ocr" `
    -o "Eval.dataset.label_file_list=[$testLabels]"

if ($LASTEXITCODE -ne 0) {
    throw "PaddleOCR 微调失败，退出码 $LASTEXITCODE"
}

Write-Host "微调完成：$saveDir"
Write-Host "下一步必须运行独立测试、ONNX 导出和 App 回归，未达到准确率门槛时禁止替换 assets/models。"
