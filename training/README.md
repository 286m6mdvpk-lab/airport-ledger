# PP-OCRv5 签单识别训练与移动端导出

## 当前数据状态

- `D:\单子`：32 张签单照片，另有用户提供的深圳航空样例 1 张。
- 已核对答案：17 张（用户直接确认 2 张，完整微信群台账核对 15 张）。
- 当前划分：train 11、val 3、test 3；台账未出现的 `staffCount` 保持 `null`，不自动脑补。
- 微信群界面采集：原始完整台账文件为 `低调人群` 42 条、`不吵不闹不炫耀` 60 条；按航班和日期补查、跨文件去重后共 103 条（低调人群 46、第二条群 57）；另有逐页界面截图和 OCR 记录。
- 微信群图片采集：两个群共保存 122 张不同哈希图片；OCR 初筛得到 26 张签单候选（其中包含 1 张需排除的航班动态屏截图）。
- 自动预标注：26 张微信候选，全部标记 `verified=false`，不得直接当作验收测试集。
- 透视表格裁剪：59 张表格、649 个字段单元图，位于 `dataset/form_ocr/cells/`。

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
  preliminary/wechat_image_triage.jsonl  微信图片 OCR 初筛结果
```

## 搭配规则

1. 同一个群内，图片与台账消息相差 10 分钟以内时进入候选。
2. 航班号、机号、登机口一致会提高候选分数。
3. 允许代发、顺序颠倒，最终由 `verified=true` 人工确认。
4. 自动预标注不能直接设置 `verified=true`。
5. 空白件数用 `null`，只有明确写“0/零”才使用 `0`。

## 采集工具

```powershell
# 逐页复制并去重群内完整台账
python tool/collect_wechat_ledger.py --group 低调人群
python tool/collect_wechat_ledger.py --group 不吵不闹不炫耀

# 在已打开的群聊中逐屏下载不同图片
python tool/collect_wechat_images.py --source-group 低调人群 --home-keys
python tool/collect_wechat_images.py --source-group 不吵不闹不炫耀 --home-keys

# OCR 初筛并准备待人工确认的预标注
python tool/triage_wechat_sign_images.py
python tool/prepare_form_dataset.py --candidate-manifest dataset/form_ocr/preliminary/wechat_image_triage.jsonl
python tool/verify_labels_from_group_ledgers.py
```

## 建议环境

- Windows + NVIDIA RTX 4060 Laptop GPU。
- 已建立 `.venv-gpu`：Python 3.12.16、PaddlePaddle GPU 3.2.2 CUDA 12.6。
- 已准备 `D:\tools\PaddleOCR` 和 `D:\models\PP-OCRv5_mobile_rec_pretrained.pdparams`。
- 训练前先运行小样本过拟合与 20–30 张留出测试集检查。

## 小样本原型训练结果

当前 17 张已核对签单生成 120 个字段行样本：

- 训练：76 行
- 验证：21 行
- 独立测试：23 行

使用 PP-OCRv5 Mobile 预训练模型在 RTX 4060 上完成 20 个 epoch、batch=2：

- 验证集最高整串准确率：10%
- 验证集字符编辑相似度：0.3511
- 独立测试整串准确率：4.55%
- 独立测试字符编辑相似度：29.17%
- 未微调基线测试编辑相似度：18.90%

这说明微调让字符相似度有所提升，但整串准确率仍远低于上线门槛。原型只保存在 `training/output/prototype_ppocrv5_rec/`，不得覆盖 `assets/models/`。逐行对比见
`training/output/prototype_test_comparison.csv`。

### 全台账合成扩充版

为避免大量群台账闲置，从 102 条未进入独立测试的台账合成 2148 条文字行；真实训练行重复加权 8 次，组合训练集共 2756 行。验证集和独立测试集仍只使用真实签单。

在 RTX 4060 上完成 3 个 epoch、batch=8：

- 验证集整串准确率：15%
- 验证集字符编辑相似度：0.3861
- 独立测试官方整串准确率：9.09%
- 独立测试官方字符编辑相似度：37.27%
- 逐行对比：23 行中 2 行完全正确，平均相似度 43.21%
- 仍未达到上线门槛，不得替换 `assets/models/`

资源位于 `training/output/prototype_ledger_augmented/`、`training/output/prototype_ledger_augmented_export/` 和
`training/output/prototype_ledger_augmented_test_comparison.csv`。

### 收紧字段裁剪后的结果

将顶行字段裁剪框收紧、避免相邻格和签字区混入后，从扩充版检查点继续训练至总计 15 轮：

- 验证集整串准确率：30%
- 验证集字符编辑相似度：0.5458
- 独立测试整串准确率：18.18%
- 独立测试字符编辑相似度：55.63%
- 航班号：1/3 完全正确，字符相似度 83.2%
- 机号：0/3 完全正确，字符相似度 60.2%
- 登机口：1/3 完全正确，字符相似度 75.0%
- 日期：0/3 完全正确，字符相似度 84.2%
- 件数：1/3 完全正确，字符相似度 50.0%

关键字段严格整串准确率仍未达到 50%，禁止替换 `assets/models/`。对应结果位于
`training/output/prototype_cropfix_test_comparison.csv`。

### 两群全量台账版

将两群重采后的 103 条去重台账全部用于扩充，合成 2148 行，组合训练 2756 行：

- 验证集最高整串准确率：25%
- 验证集最高字符编辑相似度：0.5108
- 独立测试整串准确率：13.64%
- 独立测试字符编辑相似度：47.05%

全量直接混入后独立测试低于裁剪修正版，说明新增台账存在重复表达或分布噪声，不能仅按数量判定模型更好，因此该版本只保留用于对比，不部署。

### 多轮低学习率重复训练

从最佳裁剪修正权重出发，使用全部 103 条台账对应的 2756 行组合数据进行三轮独立微调：

| 重复训练 | 学习率 | 轮数 | 验证准确率 | 验证相似度 | 测试准确率 | 测试相似度 |
|---|---:|---:|---:|---:|---:|---:|
| Repeat A | 0.00008 | 4 | 30% | 0.5792 | 18.18% | 56.32% |
| Repeat B | 0.00004 | 4 | 30% | 0.5756 | 18.18% | 55.90% |
| Repeat C | 0.00002 | 2 | 30% | 0.5673 | 18.18% | 52.92% |

Repeat A 是当前字符效果最好的原型，但严格整串准确率仍为 18.18%。关键字段严格准确率：

- 航班号：1/3（33.3%）
- 机号：0/3
- 登机口：1/3（33.3%）
- 日期：0/3
- 件数：1/3（33.3%）

仍未达到关键字段 50% 门槛，不替换 `assets/models/`。

### 全量真实照片伪标签与重复训练

在 17 张人工确认签单之外，对剩余 42 张真实照片执行了两种不依赖台账闭环的预标注：

1. 固定单元格裁剪后 OCR，并按字段格式校验。
2. 复用整图 OCR 预标注，再按同一字段格式校验。

最终得到 122 条唯一真实照片伪标签行：航班号 24、日期 39、机号 37、
登机口 12、件数 10。相同航司或相同航班号没有作为删除条件。

训练与独立测试结果：

| 实验 | 训练方式 | 独立测试严格准确率 | 独立测试逐行字符相似度 | 结论 |
|---|---|---:|---:|---|
| Repeat D | 32 条伪标签直接混入，低学习率 4 轮 | 13.64% | 56.81% | 噪声拉低严格结果 |
| Repeat E | 32 条较高置信伪标签重复 8 次 | 22.73% | 55.26% | 当前严格结果最好之一 |
| Repeat F | 32 条伪标签仅保留关键字段并重复 16 次 | 18.18% | 55.05% | 单一关键字段集造成能力偏移 |
| Repeat G | 全量 122 条伪标签重复 8 次，早期检查点 | 22.73% | 61.66% | 平均字符匹配最好，但严格仍未过门槛 |
| Repeat H | 过滤图像与标签明显矛盾样本后继续训练 | 22.73% | 56.26% | 过滤后运行稳定，但未超过 G |

Repeat G 的逐字段严格结果仍为：航班号 1/3、机号 0/3、登机口 2/3、
日期 0/3、件数 1/3。整体上没有关键字段达到稳定 50% 以上的上线要求，
因此 `assets/models/pp_ocrv5_rec_mobile.onnx` 保持不变。

伪标签一致性检查发现 122 条中有 77 条与裁剪图明显矛盾，只有 45 条达到
0.75 字符相似度。矛盾主要来自同一张签单的多个照片副本、局部裁剪错位和
整图标签不能直接代表固定单元格。脚本与明细：

- `tool/build_real_pseudo_labels.py`
- `tool/filter_consistent_pseudo_labels.py`
- `dataset/form_ocr/ppocr_rec/pseudo_report.json`
- `dataset/form_ocr/ppocr_rec/pseudo_consistency_report.json`

### 字段单独训练与历史词表

单独训练航班号模型后，独立测试字符相似度从 85.35% 提高到 87.78%，但严格
准确率仍为 1/3，未达到 50%；验证集只有 3 张，模型也容易出现输出收缩，因此
没有部署。

从 102 条非测试台账记录建立离线词表后，直接取最近航班号/机号会把已经格式
合法但未出现过的新号码改错，例如把正确的 `CZ8985` 改成其他航班号。因此该
词表只能用于“格式不合法后的候选提示”，不能直接覆盖合法识别结果。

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
