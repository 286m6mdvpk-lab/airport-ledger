# PP-OCRv5 签单识别训练与移动端导出

## 当前数据状态

- `D:\单子`：32 张签单照片。
- 人工确认答案：2 张（`dataset/form_ocr/labels/labels.jsonl`）。
- 微信群界面采集：9 条可确认的完整台账文本，及其原始 OCR 页面。
- 自动预标注：32 张，全部标记 `verified=false`，不得直接当作验收测试集。
- 透视表格裁剪：32 张表格、384 个字段单元图，位于 `dataset/form_ocr/cells/`。

当前数量不足以执行满足门槛的微调，因此训练脚本设置了数据量守门条件。

## 目录

```text
dataset/form_ocr/
  images/                 原始签单副本
  cells/<图片名>/         透视矫正后的表格与 11 个字段单元
  preliminary/            自动 OCR 预标注和待核对候选
  labels/labels.jsonl     仅保存 verified=true 的人工确认答案
  train/ val/ test/       按人工确认答案划分
  wechat_raw/             微信聊天搜索界面 OCR 原始结果
```

## 搭配规则

1. 同一个群内，图片与台账消息相差 10 分钟以内时进入候选。
2. 航班号、机号、登机口一致会提高候选分数。
3. 允许代发、顺序颠倒，最终由 `verified=true` 人工确认。
4. 自动预标注不能直接设置 `verified=true`。
5. 空白件数用 `null`，只有明确写“0/零”才使用 `0`。

## 建议环境

- Windows + NVIDIA RTX 4060 Laptop GPU。
- CUDA 驱动已安装，但还需要安装 CUDA 版 PaddlePaddle 和 PaddleOCR。
- 训练前先运行小样本过拟合与 20–30 张留出测试集检查。

## 微调

使用 PaddleOCR 官方 PP-OCRv5 Mobile 识别配置作为基础，不从头训练：

```powershell
powershell -ExecutionPolicy Bypass -File training/train_ppocrv5_rec.ps1 `
  -PaddleOCRDir D:\tools\PaddleOCR `
  -PretrainedModel D:\models\PP-OCRv5_mobile_rec_pretrained `
  -Epochs 60
```

脚本会先检查人工确认标签数量。少于 150 张训练样本或少于 20 张独立测试样本时会直接停止，避免用少量未核对数据训练后覆盖线上模型。

## 导出

导出目标必须与 App 当前插件兼容：

- 检测模型：`[N, 3, H, W] -> [N, 1, H, W]`
- 识别模型：`[N, 3, 48, W] -> 类别维 18385`
- 文件：
  - `pp_ocrv5_det_mobile.onnx`
  - `pp_ocrv5_rec_mobile.onnx`
  - `pp_ocrv5_dict.txt`

导出后先替换测试包，只有测试集达到：

- 航班号、机号、登机口、日期、件数 ≥ 98%
- 检查人、承运方 ≥ 85%–90%
- 空白/0 分支无混淆
- 安检/地服/承运方无串栏

才允许覆盖正式模型。否则保留原模型作为回退。
