param(
    [string]$PaddleOCRDir = 'D:\tools\PaddleOCR',
    [string]$Checkpoint = 'D:\ppt\airport_ledger\training\output\prototype_ppocrv5_rec\best_accuracy',
    [string]$TestListName = 'test_list.txt'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$python = Join-Path $root '.venv-gpu\Scripts\python.exe'
$dataDir = Join-Path $root 'dataset\form_ocr\ppocr_rec'
$testList = Join-Path $dataDir $TestListName
$config = Join-Path $PaddleOCRDir 'configs\rec\PP-OCRv5\PP-OCRv5_mobile_rec.yml'
$dict = Join-Path $PaddleOCRDir 'ppocr\utils\dict\ppocrv5_dict.txt'

if (-not (Test-Path -LiteralPath $python)) { throw "缺少 GPU Python：$python" }
if (-not (Test-Path -LiteralPath "$Checkpoint.pdparams")) { throw "缺少检查点：$Checkpoint.pdparams" }
if (-not (Test-Path -LiteralPath $testList)) { throw "缺少测试列表：$testList" }

$forwardData = $dataDir.Replace('\', '/')
$forwardTest = $testList.Replace('\', '/')
$forwardCheckpoint = $Checkpoint.Replace('\', '/')
$forwardDict = $dict.Replace('\', '/')
$overrides = @(
    "Global.checkpoints=$forwardCheckpoint",
    "Global.use_gpu=True",
    "Global.distributed=False",
    "Global.character_dict_path=$forwardDict",
    "Eval.dataset.data_dir=$forwardData",
    "Eval.dataset.label_file_list=[$forwardTest]",
    "Eval.loader.batch_size_per_card=1",
    "Eval.loader.num_workers=0"
)

$env:PYTHONPATH = $PaddleOCRDir
Push-Location $PaddleOCRDir
try {
    & $python 'tools\eval.py' `
        -c 'configs\rec\PP-OCRv5\PP-OCRv5_mobile_rec.yml' `
        -o $overrides
    if ($LASTEXITCODE -ne 0) {
        throw "独立测试失败，退出码 $LASTEXITCODE"
    }
}
finally {
    Pop-Location
}
