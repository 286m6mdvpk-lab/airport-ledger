param(
    [int]$Epochs = 6,
    [string]$PaddleOCRDir = 'D:\tools\PaddleOCR',
    [string]$PretrainedModel = 'D:\models\PP-OCRv5_mobile_rec_pretrained.pdparams',
    [string]$OutputName = 'prototype_ppocrv5_rec',
    [string]$ResumeCheckpoint = '',
    [string]$TrainListName = 'train_list_combined.txt',
    [string]$ValListName = 'val_list.txt',
    [double]$LearningRate = 0.0005,
    [int]$WarmupEpochs = 1,
    [int]$BatchSize = 8,
    [int]$EvalBatchSize = 4,
    [int]$MinTrainRows = 40,
    [int]$MinValRows = 10
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv-gpu\Scripts\python.exe'
$dataDir = Join-Path $root 'dataset\form_ocr\ppocr_rec'
$trainList = Join-Path $dataDir $TrainListName
$valList = Join-Path $dataDir $ValListName
$saveDir = Join-Path $root "training\output\$OutputName"
$config = Join-Path $PaddleOCRDir 'configs\rec\PP-OCRv5\PP-OCRv5_mobile_rec.yml'
$dict = Join-Path $PaddleOCRDir 'ppocr\utils\dict\ppocrv5_dict.txt'

if (-not (Test-Path -LiteralPath $python)) { throw "缺少训练 Python：$python" }
if (-not (Test-Path -LiteralPath $trainList)) { throw "缺少训练列表：$trainList" }
if (-not (Test-Path -LiteralPath $valList)) { throw "缺少验证列表：$valList" }
if (-not (Test-Path -LiteralPath $config)) { throw "缺少 PP-OCRv5 配置：$config" }
if (-not (Test-Path -LiteralPath $dict)) { throw "缺少 PP-OCRv5 字典：$dict" }
if (-not $ResumeCheckpoint -and -not (Test-Path -LiteralPath $PretrainedModel)) {
    throw "缺少预训练模型：$PretrainedModel"
}
if ($ResumeCheckpoint -and -not (Test-Path -LiteralPath "$ResumeCheckpoint.pdparams")) {
    throw "缺少恢复检查点：$ResumeCheckpoint.pdparams"
}

$trainCount = @(Get-Content -LiteralPath $trainList -Encoding UTF8 | Where-Object { $_.Trim() }).Count
$valCount = @(Get-Content -LiteralPath $valList -Encoding UTF8 | Where-Object { $_.Trim() }).Count
if ($trainCount -lt $MinTrainRows -or $valCount -lt $MinValRows) {
    throw "原型训练行样本不足：train=$trainCount, val=$valCount"
}

$forwardData = $dataDir.Replace('\', '/')
$forwardSave = $saveDir.Replace('\', '/')
$forwardModel = $PretrainedModel.Replace('\', '/')
$forwardResume = $ResumeCheckpoint.Replace('\', '/')
$forwardDict = $dict.Replace('\', '/')
$forwardTrain = $trainList.Replace('\', '/')
$forwardVal = $valList.Replace('\', '/')
$learningRateText = ([double]$LearningRate).ToString(
    '0.##########',
    [System.Globalization.CultureInfo]::InvariantCulture
)

New-Item -ItemType Directory -Force -Path $saveDir | Out-Null
$env:PYTHONPATH = $PaddleOCRDir
$overrides = @(
    "Global.save_model_dir=$forwardSave",
    "Global.epoch_num=$Epochs",
    "Global.use_gpu=True",
    "Global.distributed=False",
    "Global.save_epoch_step=2",
    "Global.eval_batch_step=[0,50]",
    "Global.print_batch_step=5",
    "Global.character_dict_path=$forwardDict",
    "Global.use_visualdl=False",
    "Optimizer.lr.learning_rate=$learningRateText",
    "Optimizer.lr.warmup_epoch=$WarmupEpochs",
    "Train.dataset.data_dir=$forwardData",
    "Train.dataset.label_file_list=[$forwardTrain]",
    "Train.loader.batch_size_per_card=$BatchSize",
    "Train.loader.num_workers=0",
    "Train.loader.drop_last=False",
    "Train.sampler.first_bs=$BatchSize",
    "Train.sampler.fix_bs=True",
    "Eval.dataset.data_dir=$forwardData",
    "Eval.dataset.label_file_list=[$forwardVal]",
    "Eval.loader.batch_size_per_card=$EvalBatchSize",
    "Eval.loader.num_workers=0"
)
if ($ResumeCheckpoint) {
    $overrides += "Global.checkpoints=$forwardResume"
} else {
    $overrides += "Global.pretrained_model=$forwardModel"
}
Push-Location $PaddleOCRDir
try {
    & $python 'tools\train.py' `
        -c 'configs\rec\PP-OCRv5\PP-OCRv5_mobile_rec.yml' `
        -o $overrides
    if ($LASTEXITCODE -ne 0) {
        throw "PP-OCRv5 原型训练失败，退出码 $LASTEXITCODE"
    }
}
finally {
    Pop-Location
}

Write-Host "原型训练完成：$saveDir"
Write-Host "该结果只用于验证训练链路，未经独立测试前禁止替换 assets/models。"
