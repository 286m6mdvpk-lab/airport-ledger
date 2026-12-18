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
- 拍照或相册选择后先保存照片到本地，再发起 8 秒限时视觉识别。
- 无网、超时或识别失败时标记“待识别”，不阻塞撤岗、保存与台账预览。
- 识别结果进入可编辑表单，件数、检查人、机号等字段都可人工覆盖。
- 按固定标点模板生成台账，并可复制到剪贴板。
- 任务、时间戳、字段、照片路径和识别状态使用 SQLite 本地持久化。
- 手机与平板宽度自适应布局。

## 视觉模型配置

`VisionApi` 默认请求 DeepSeek Chat Completions 地址，也可配置为任意 OpenAI 兼容视觉模型。照片会在独立 isolate 中按最长边 1600 像素、JPEG 质量 82 压缩，再转 Base64 上传。密钥不写入代码，通过运行参数注入：

```powershell
flutter run `
  --dart-define=VISION_API_URL=https://api.deepseek.com/chat/completions `
  --dart-define=VISION_API_KEY=your-key `
  --dart-define=VISION_MODEL=deepseek-chat
```

如果所选 DeepSeek 模型不支持图片输入，请把 URL 与模型名替换为已获授权的视觉模型接口。未配置服务、网络失败、超时或 JSON 解析失败时，App 仍可正常使用全部时间节点、人工填写、本地保存和台账生成；识别状态保持“待识别”。

## 检查

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Android 工程已配置 `compileSdk = 37`、Java 17 core library desugaring、通知/精确闹钟/联网权限。iOS 已配置相机与相册权限说明，以及本地通知代理。
