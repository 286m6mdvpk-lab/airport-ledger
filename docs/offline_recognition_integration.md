# 离线签单识别接入说明

## 当前状态

- Flutter 端已经具备 `offlineOnly`、`auto`、`cloudOnly` 三种识别模式。
- “仅离线”不会调用任何网络或云端接口。
- 离线模型通过方法通道 `airport_ledger/local_ocr` 接入，返回现有 11 字段 JSON。
- 当前仓库没有训练并导出的 ONNX/TFLite 模型，因此原生端尚未打包推理代码；选择“仅离线”时会明确标记“待识别”，不会伪造识别结果。

## Android / iOS 原生通道约定

方法 `isModelAvailable`：

```text
返回值：bool
```

方法 `recognizeImage`：

```json
{
  "path": "/local/form.jpg",
  "timeoutMs": 8000
}
```

成功返回：

```json
{
  "fields": {
    "airline": "",
    "flightDate": "",
    "flightNo": "",
    "aircraftNo": "",
    "gate": "",
    "baggageCount": 0,
    "staffCount": 0,
    "securityStaff": [],
    "groundStaff": "",
    "carrierRep": "",
    "remark": ""
  },
  "confidence": 0.0,
  "minimumConfidence": 0.0
}
```

模型或图片不可用时返回：

```json
{
  "message": "可读的失败原因"
}
```

## 模型导出后需要补齐

1. 将量化的移动模型放入 `assets/models/`，并记录 SHA-256 和版本。
2. Android 使用 ONNX Runtime Mobile 或 Paddle Lite 实现上述方法通道。
3. iOS 使用对应的 ONNX Runtime / Core ML 实现相同协议。
4. 在真机上验证单张耗时、峰值内存、飞行模式、低置信度回退和连续点击流畅性。

Flutter 侧的 8 秒总等待、低置信度人工确认、拍照先存本地、可编辑回填以及台账模板均已保持不变。
