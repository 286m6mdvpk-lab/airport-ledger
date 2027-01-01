# Friday 语音助手 iOS 第一版

## 启用范围

- iOS 原生构建默认启用。
- 正式 Web/PWA 与 Android 保持关闭，不显示 Friday 胶囊、对话面板或设置卡。
- 电脑预览只在 `FRIDAY_PREVIEW=true` 的独立构建中启用。

## 电脑预览

预览产物：

```text
preview/friday_web_build/
```

重新构建：

```powershell
flutter build web --release `
  --dart-define=FRIDAY_PREVIEW=true `
  --base-href / `
  --output preview/friday_web_build
```

启动并打开：

```powershell
powershell -ExecutionPolicy Bypass -File tool/start_friday_preview.ps1
```

预览地址默认是 `http://127.0.0.1:8790/`。浏览器首次点击情景按钮或“试听声音”后会播放系统合成男声/管家风声音。

## 第一版闭环

- 主动唤醒：`Friday`、`Friday，今天穿什么`、单独唤醒后 10 秒内继续说。
- 对讲机通知：`五两幺有溢出行李` → 缓存触发时刻 → 问是否记录 → `是/否/不` → 二次询问 → 10 秒超时取消。
- 两分钟防重复：同一机位、同一关键词短时间只询问一次。
- 到岗：`调度，五两幺溢出行李已到岗` 直接匹配当天最近未到岗任务；无任务时新建并提示补通知时间。
- 撤岗：`五两幺撤岗` 必须确认，确认后按既有规则计算检查完毕。
- 台账：`生成台账` 必须确认，生成并复制。
- 拍照：锁屏或后台时只提示解锁打开相机，不静默调用。
- 管家指令：天气穿衣建议、今日日程、音乐跳转/查询、年会建议、新增日程确认。
- 日常资讯：今日头条、国内、国际、财经、体育、科技新闻；播报后继续说“第二条”可听摘要。
- 现场简报：今日总单、进行中、已完成、未发群数量、未撤岗机位、当前任务和到岗短句重复制。
- 对话控制：说“改成五六拐”纠正待确认机位；支持重复上一句、临时安静、恢复声音、时间日期和打开系统设置。
- 配置：唤醒词、称呼、声音开关、声音气质、收音/输出源、灵敏度、值班监听、蓝牙自动监听、天气城市、每日播报时间、权限入口和测试按钮。

## iOS 原生层

`ios/Runner/FridayNativePlugin.swift` 提供：

- AVAudioEngine 实时电平和 AVSpeechSynthesizer 本地播报；
- SFSpeechRecognizer 连续语音识别，优先设备端识别；
- 播报期间停止向识别器送音频，避免 Friday 听到自己；
- 蓝牙 HFP/A2DP 路由选择；
- EventKit 读取今日日程和创建确认后的日程；
- CoreLocation 获取当前位置，拒绝后由手动城市降级；
- WatchConnectivity 状态与消息协议预留；
- 本地系统音乐/网易云 URL 跳转。

`Info.plist` 已配置后台音频、麦克风、语音识别、日历、定位、蓝牙、音乐和通知用途说明。

## 声音说明

第一版默认使用云端神经男声，不再只依赖系统 TTS：

- 沉稳管家风：`zh-CN-YunyangNeural`，降速 -8%、降音高 -6Hz；
- 现场指挥风：`zh-CN-YunjianNeural`，降速 -10%、降音高 -6Hz；
- 简洁助手风：`zh-CN-YunxiNeural`，降速 -6%、降音高 -4Hz；
- 清亮动漫女主风：`zh-CN-XiaoyiNeural`，原创二次元气质；
- 温柔动漫女主风：`zh-CN-XiaoxiaoNeural`，自然陪伴型气质；
- 英文：`en-GB-RyanNeural`；
- 云端合成失败时自动退回 iOS `AVSpeechSynthesizer`，不会阻塞操作。

电影 JARVIS 的原声和演员声纹受版权及声音权保护，不能直接提取、克隆或伪装成同一人。当前目标是尽量接近“低沉、克制、英式管家、现场指挥”的声音气质；正式商用仍建议提供已获授权的 Azure/阿里云音色 ID。

## 云端 ASR/TTS 待提供

当前已上线：

- 共享视觉 OCR；
- Friday 文字建议 `/api/friday/chat`；
- Friday 中文/英文神经语音 `/api/friday/tts`；
- Friday 日常新闻 `/api/friday/news`；
- 账号同步与管理员查看。

若要把识别与播报完全切到阿里云百炼正式账号，请提供：

1. 阿里云百炼 API Key（只配置到 Cloudflare Secret，不写进 iOS）。
2. 可用的 Paraformer/Qwen-Omni ASR Endpoint、模型名和调用协议。
3. 可用的 CosyVoice TTS Endpoint、模型名、授权音色 ID。
4. 可接受的上传区域、配额和计费上限。

没有上述凭据时，第一版自动使用 iOS 本地语音识别与 AVSpeechSynthesizer，不会伪造云端成功。

## 已知限制

- iOS 被用户强杀后不能继续后台监听，必须重新打开 App 和开关。
- 后台监听会增加耗电，系统会显示麦克风橙点。
- iOS 不允许第三方 App 静默向前台音乐 App 发送暂停/下一首/上一首；只能打开音乐 App 或网易云搜索页让用户确认。
- Watch 仅预留 WatchConnectivity 协议，不含 watchOS 伴生 App。
- 电脑预览不直接调用麦克风，使用情景按钮和输入框模拟语音；播报使用浏览器系统声音。
- 当前工作环境是 Windows，但已通过 GitHub Actions 的 macOS runner 真实执行 iOS Release 构建；运行 `53088826512` 成功，并生成约 50.6 MB 的 `Runner-unsigned-ipa` 未签名工件。真机安装、签名、麦克风/后台音频实测仍需要 iPhone 与 Apple 签名流程。
