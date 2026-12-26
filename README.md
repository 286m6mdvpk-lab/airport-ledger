# 机场登机口行李安检台账 App

Flutter 移动端应用，支持 iOS 与 Android。业务规范位于
`.agents/skills/airport-ledger/SKILL.md`。

## 手机网页版与管理员同步

- 独立网页版：`web_pwa/`
- 本机账号与完整单同步服务：`server/`
- 启动：`powershell -ExecutionPolicy Bypass -File .\start_web_lan.ps1`
- 说明：[docs/WEB_LAN_OFFLINE.md](docs/WEB_LAN_OFFLINE.md)

网页版面向 iPhone Safari 与安卓 Chrome，可添加到主屏幕。任务、照片、时间、
离线 OCR、台账和现场纠错样本先保存在手机本地；联网后完整单自动同步给管理员。

## iOS 构建与分发

详见 [docs/IOS_BUILD_AND_DISTRIBUTION.md](docs/IOS_BUILD_AND_DISTRIBUTION.md)。

- GitHub Actions：`.github/workflows/ios-build.yml` 生成 `Runner-unsigned.ipa`
- Android Actions：`.github/workflows/android-build.yml` 生成 `app-release.apk`
- 可选签名 TestFlight：根目录 `codemagic.yaml`

## 第二阶段主题、教学与音效

- 五套应用内主题：玫瑰红与白色（默认）、三丽鸥风、蜘蛛侠：纵横宇宙、
  艾尔登法环、Minecraft；设置页切换并本地持久化。
- 各主题使用独立的轻量背景绘制、卡片边框、时间按钮样式、稳定任务装饰和
  1–4 级成长徽记；切换视觉不修改任务、时间、照片、识别或审计数据。
- 教学模式包含新建选机位、通知、到场短句、拍单核对、行李/锂电池拍照、
  撤岗发群、统计导出共 7 步，支持上一步、下一步、跳过和主题化主讲样式。
- 固定后现代赛博航迹桌面图标与启动页，不随主题变化；包含 15 个 iOS 图标、
  3 个 iOS 启动图、Android 传统/自适应图标和启动图。
- 操作音效为 5 套主题 × 17 个事件，共 85 个离线原创合成 WAV，统一
  44.1kHz/16-bit、淡入淡出和峰值归一；默认开启，可全局静音，可切换轻震动。
- 音效生成脚本：`tool/generate_theme_sounds.py`；图标生成脚本：
  `tool/generate_phase2_brand_assets.py`；iOS 环境检测脚本：
  `tool/check_ios_environment.ps1`。

## 已实现

- 第一阶段简洁响应式界面：多任务主页、执行页、发群确认、PDF 导出、
  修改记录、设置与诊断。
- 通知、到场、开始检查、检查完毕、撤岗五个完整日期时间；均可在时间轴
  点击后用滚轮修改，保存毫秒时间戳并显示为 `HHmm`。
- 通知、到场、撤岗按钮二次确认，弹窗携带当前机位和航班号；到场后自动
  写剪贴板，修改机位或任务类型时自动覆盖剪贴板。
- 到岗后 2 分钟提醒默认关闭，可在设置页开启。
- 多任务并行、未撤岗置顶、按通知日期统计、分页检索和稳定随机装饰/等级。
- 手动修改时间与关键字段写入本地审计日志；重置保留日志，删除任务级联
  清理照片、日志和诊断记录。
- 照片按签单 `2000px/Q85`、行李与锂电池 `1600px/Q78` 压缩后保存在本地；
  支持分类拍照、永久删除、清理归档照片和相册兜底保存。
- App 内置 PP-OCRv5 Mobile 检测模型、识别模型和字典，不要求用户填写
  URL、API Key 或模型配置。
- 签单识别按安检、地服代理、承运方表头语义绑定；空白件数/人数保持为空，
  连笔或低置信字段进入可编辑表单人工确认。
- 支持锂电池结构化物品、箱数备注、候选勾选确认和自定义检查结果。
- 发微信群前可勾选照片、复制台账、系统多图分享，并在返回后确认是否已发；
  支持保存到相册并复制文字的兜底。
- 合并 PDF 按日期范围选择任务，仅导出签单图片、一页一张、不含页眉页脚、
  行李/锂电池照片及台账文字。
- SQLite v4 本地保存多任务、时间、字段、照片分类、审计、诊断和设置；
  第一阶段测试版覆盖升级不迁移旧实验数据。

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
