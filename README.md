# 机场登机口行李安检台账 App

Flutter 移动端应用，支持 iOS 与 Android。业务规范位于
`.agents/skills/airport-ledger/SKILL.md`。

## iOS 构建与分发

详见 [docs/IOS_BUILD_AND_DISTRIBUTION.md](docs/IOS_BUILD_AND_DISTRIBUTION.md)。

- GitHub Actions：`.github/workflows/ios-build.yml` 生成 `Runner-unsigned.ipa`
- Android Actions：`.github/workflows/android-build.yml` 生成 `app-release.apk`
- 可选签名 TestFlight：根目录 `codemagic.yaml`

## 已实现

- 通知、到岗、开始检查、撤岗四个时间节点，毫秒时间戳本地保存并显示为 `HHmm`。
- 通知、到岗、撤岗点击或长按均弹窗二次确认。
- 到岗后自动预填“到岗 + 2 分钟”的开始检查时间，并安排本地通知。
- 撤岗时自动计算“撤岗 - 2 分钟”的检查完毕时间。
- 强制执行到岗、开始检查、撤岗前后的时间校验。
- 拍照或相册选择后先保存照片到本地，再发起 8 秒限时离线识别。
- App 内置 PP-OCRv5 Mobile 检测模型、识别模型和字典，不要求用户填写
  URL、API Key 或模型配置。
- 无网、超时或识别失败时标记“待识别”，不阻塞撤岗、保存与台账预览。
- 识别结果进入可编辑表单，件数、检查人、机号等字段都可人工覆盖。
- 按固定标点模板生成台账，并可复制到剪贴板。
- 任务、时间戳、字段、照片路径和识别状态使用 SQLite 本地持久化。
- 手机与平板宽度自适应布局。

## 内置识别

识别引擎随 App 打包，不需要用户连接 OCR、云端接口或填写密钥：

- 检测模型：`assets/models/pp_ocrv5_det_mobile.onnx`
- 识别模型：`assets/models/pp_ocrv5_rec_mobile.onnx`
- 中文字典：`assets/models/pp_ocrv5_dict.txt`
- 运行方式：Android / iOS 原生 ONNX Runtime，完全在手机本机推理
- 总超时：8 秒；飞行模式、识别失败或超时都不会阻塞撤岗和台账生成

首次识别会把内置模型复制到应用私有目录，之后直接复用。原始签单照片、
识别结果和人工修正内容都只保存在本机。详细说明见
[docs/offline_recognition_integration.md](docs/offline_recognition_integration.md)。

## 检查

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

Android 工程已配置 `compileSdk = 37`、Java 17、NDK、arm64-v8a 和
ONNX Runtime/OpenCV 原生构建。iOS 已配置 CocoaPods、静态框架、相机与相册
权限说明以及本地通知代理。
