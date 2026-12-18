# PP-OCRv5 离线签单识别接入说明

## 当前实现

- 识别引擎：PP-OCRv5 Mobile 中文检测模型和识别模型。
- 模型文件随 App 打包，约 21.5 MB，不依赖首次启动下载。
- Android 与 iOS 通过原生 ONNX Runtime 在手机本机完成推理。
- 设置页不再提供 Base URL、API Key、Model 或云端/离线切换项。
- 原始签单照片只保存在应用私有目录，识别过程不请求网络。

模型位于 `assets/models/`：

| 文件 | 用途 |
| --- | --- |
| `pp_ocrv5_det_mobile.onnx` | 文本框检测 |
| `pp_ocrv5_rec_mobile.onnx` | 中文和字段识别 |
| `pp_ocrv5_dict.txt` | UTF-8 中文字符字典 |

首次识别时，模型会从 Flutter assets 复制到应用支持目录，后续启动直接读取。

## 识别流程

1. 相机或相册取得签单照片后，先把照片写入应用本地目录和 SQLite。
2. `OfflineVisionEngine` 调用内置 PP-OCRv5，不发起网络请求。
3. 依次尝试原图以及 90°、180°、270° 方向；任一方向取得足够字段后提前结束。
4. `FormOcrParser` 将文本规范化为航司、日期、航班号、机号、登机口、件数、
   人数和人员字段。
5. 航班号转大写；机号只按飞机注册号处理并统一为 `B-` 开头；登机口限制为
   500–599，后缀仅无、A、B。
6. 结果进入现有可编辑表单。识别失败、超时或字段缺失均可人工修正。

整个流程最长等待 8 秒。超时、模型异常或低可信度不会阻塞撤岗、自动保存和
台账生成。

## 平台配置

### Android

- 使用 `flutter_paddle_ocr_v5` 原生插件、ONNX Runtime 和 OpenCV。
- App 只打包 `arm64-v8a`。
- 插件原生编译使用 NDK `27.3.13750724`；其他 Flutter Android 插件使用
  NDK `28.2.13676358`，本地与 GitHub Actions 均需预装两者。
- CMake 版本为 `3.22.1`。

### iOS

- 最低 iOS 15.1，使用 CocoaPods 静态框架。
- 插件依赖 `onnxruntime-c`，构建时获取 OpenCV 4.5.5 iOS framework。
- 需保留 `NSCameraUsageDescription` 和相册权限说明。
- 真机 arm64 构建；当前 OpenCV framework 不支持 arm64 模拟器切片。

## 人工复核边界

PP-OCRv5 对印刷中文、日期、航班号、机号、登机口和件数通常更稳定；连笔、涂改、
反光或低清晰度的手写人名仍可能漏识别或误识别。App 会始终把结果放入可编辑表单，
尤其需要核对：

- 安检检查人、地服代理和承运方代表的手写姓名；
- 机号中被涂写或连写的数字；
- 同一笔业务临时补充后的最终件数；
- 航班号中字母与数字连写的位置。
