# iOS 构建与安装说明

## 工程配置

- Bundle ID：`com.airport.ledger`
- App 显示名：`现场安检台账`
- Version：`1.0.0`
- 本地默认 Build Number：`1`
- 云端构建：GitHub Actions 使用 `github.run_number`，Codemagic 使用 `PROJECT_BUILD_NUMBER`，未设置时使用 UTC 时间 `yyyyMMddHHmm`
- 最低 iOS 版本：`15.1`
- 使用 CocoaPods 静态框架；OCR 插件固定为仓库内版本，iOS 运行时固定为带 SHA-256 校验的 `onnxruntime-c 1.26.0`

## 当前 Windows 环境

Windows 不能运行 Xcode，也不能在本地生成有效 iOS IPA。当前已完成：

- iOS 工程配置
- 权限与 Keychain 权限文件
- 固定赛博航迹图标和启动图
- GitHub Actions 与 Codemagic 流水线
- 私有仓库 `286m6mdvpk-lab/airport-ledger`
- `iOS Unsigned IPA` 与 `Android Release APK` 自动构建
- 本地 Sideloadly、Apple Mobile Device Support 和 iPhone 连接已配置

当前没有 Apple Developer 账号、签名证书或 App Store Connect API Key，因此**没有生成签名 IPA，也没有上传 TestFlight**。

## 使用 GitHub Actions 获取未签名 IPA

仓库已经创建为 Private。后续更新只需：

```bash
git add .
git commit -m "Update app"
git push -u origin main
```

2. 打开 `https://github.com/286m6mdvpk-lab/airport-ledger/actions`。
3. 等待 `iOS Unsigned IPA` 工作流完成。
4. 在运行详情页下载 `Runner-unsigned-ipa` Artifact。
5. 解压后得到 `Runner-unsigned.ipa`。

同一仓库的 `Android Release APK` 工作流会生成 `app-release.apk`。
也可以在两份 workflow 页面点击 `Run workflow` 手动触发。

## Windows 安装未签名 IPA

`Runner-unsigned.ipa` 不能直接安装，Windows 上需要使用 Sideloadly 或 AltStore 以 Apple ID 签名。

### Sideloadly

1. 在 Windows 安装 Sideloadly，并安装/启动 iTunes 与 iCloud 的 Windows 版本，使电脑可以识别 iPhone/iPad；这些前置条件当前电脑已配置。
2. 使用数据线连接设备，在设备上信任电脑并开启“开发者模式”。
3. 将 `Runner-unsigned.ipa` 拖入 Sideloadly。
4. 输入自己的 Apple ID。不要把密码、验证码或描述文件发给其他人。
5. 签名并安装到设备。
6. 首次运行时，在“设置 → 通用 → VPN与设备管理”中信任对应开发者描述文件。

免费 Apple ID 的签名通常 **7 天失效**，过期后需要重新签名安装。Bundle ID `com.airport.ledger` 如果已被其他人的免费签名占用，需要在自己的 Apple ID 下使用唯一 Bundle ID 重新签名。

`flutter_secure_storage` 使用 iOS Keychain。工程已加入 Keychain Sharing entitlements，但免费签名工具是否把该能力写入临时描述文件取决于 Sideloadly/AltStore 和 Apple 账号权限；如果本机 Keychain 写入失败，应优先改用带有 Keychain Sharing 能力的付费开发者签名或 TestFlight。

### AltStore

- 在设备与 Windows 上安装 AltStore/AltServer。
- 将 `Runner-unsigned.ipa` 导入 AltStore 后用自己的 Apple ID 自签。
- 免费账号同样需要约 7 天续签。

## 使用 TestFlight 或 Ad Hoc 正式分发

需要付费 Apple Developer Program 账号。

1. 在 Apple Developer 后台注册 App ID：`com.airport.ledger`。当前账号状态：**未提供/未配置**。
2. 在 Xcode 或 Codemagic 中绑定 Team、App Store 分发证书和 Provisioning Profile。
3. 在 Codemagic UI 配置 Apple Developer 与 App Store Connect 集成。
4. 上传 `codemagic.yaml` 对应的私有仓库。
5. 工作流会执行 `xcode-project use-profiles`、构建签名 IPA，并提交 TestFlight。

在提供 Apple Developer 账号、Team ID、分发证书、Provisioning Profile 与
App Store Connect API Key 之前，不会运行 TestFlight 上传任务，也不会把未签名
Artifact 声称为可自动更新的 TestFlight 版本。

禁止把 Apple 密码、证书密码、App Store Connect API 私钥 `.p8`、Provisioning Profile 明文写入仓库。应放在 GitHub/Codemagic Secrets 或受控的签名管理系统。

Ad Hoc 分发需要收集测试设备 UDID，并为这些设备创建 Ad Hoc Profile；TestFlight 不需要收集 UDID，更适合跨设备长期测试。
