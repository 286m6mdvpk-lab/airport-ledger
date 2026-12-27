# Flutter Web + PWA：腾讯云 COS 静态网站托管（备用）

## 1. 创建存储桶

1. 登录腾讯云 COS 控制台并创建存储桶。
2. 选择与使用者最近的国内地域；若使用国内地域并通过自定义域名访问，域名需完成
   ICP 备案。
3. 访问权限选择“私有写，公有读”。不要开启“公有写”。
4. 记录存储桶名、地域（例如 `ap-guangzhou`）和后续绑定的自定义域名。

## 2. 开启静态网站

在存储桶的 **基础配置 → 静态网站** 中：

- 开启静态网站；
- 索引文档：`index.html`；
- 错误文档：`index.html`（本项目为单页应用，路由回退到入口页）；
- 保存配置。

腾讯云 2024 年后新建存储桶的默认域名不能直接用于渲染静态网页，必须绑定已备案且
正常解析的自定义域名。HTTPS 证书可在 COS 自定义域名设置或 EdgeOne 侧配置。

## 3. 构建

如果使用自定义域名根路径，构建时不带 GitHub Pages 子路径：

```powershell
flutter build web --release --no-web-resources-cdn
```

如果站点也部署在域名下的子目录（例如 `https://example.com/ledger/`），则必须传入
对应的 base href：

```powershell
flutter build web --release --no-web-resources-cdn --base-href "/ledger/"
```

构建完成后确认以下文件都在 `build/web` 根目录：

```text
index.html
manifest.json
flutter_service_worker.js
sqlite3.wasm
sqflite_sw.js
```

## 4. 上传

控制台上传：进入存储桶 **文件列表**，把 `build/web` 中的“全部文件和子目录”上传到
桶根目录，保留 `assets/`、`icons/`、`canvaskit/` 等目录结构。

`coscmd` 示例（先通过 `coscmd config` 配置 SecretId、SecretKey、Bucket 和 Region；
密钥只应保存在本机，不要提交到仓库）：

```powershell
coscmd config -a "<SecretId>" -s "<SecretKey>" -b "<bucket-name>-<appid>" -r "<region>"
coscmd upload -r build/web/ /
coscmd list /
```

上传后刷新自定义域名首页，并在浏览器 Network 中确认：

- `/index.html`
- `/manifest.json`
- `/flutter_service_worker.js`
- `/sqlite3.wasm`
- `/sqflite_sw.js`

均返回 200，MIME 类型正确，页面没有 404 或白屏。

## 5. OCR 与 HTTPS

在应用“设置与诊断”中填写 OCR Base URL、API Key 和 Model。浏览器调用第三方 OCR
接口时，该接口必须允许当前 COS/自定义域名的 CORS 请求。若接口不能开放 CORS，应部署
同源或可信域名下的后端代理，并避免把长期 API Key 下发到浏览器。

应用部署完成后建议：

1. 在 COS 自定义域名或 EdgeOne 配置有效 HTTPS 证书；
2. 强制 HTTPS；
3. 为 `index.html`、`flutter_service_worker.js` 设置较短缓存，为带版本哈希的资源
   设置长期缓存；
4. 每次发布后清除旧 service worker 或等待浏览器更新激活，再做强刷新验收。

## 6. 验证清单

1. 新建任务 → 通知 → 到场，短句自动复制；剪贴板受限时应自动选中并显示“点击复制”。
2. 拍照/选图后先保存到 IndexedDB，再调用 OCR；断网或接口失败时任务不阻塞。
3. 行李/锂电池照片分类正确，刷新页面后照片与识别字段仍在。
4. 撤岗后生成台账，示例标点和换行逐字一致；空白件数不为 0，明确 0 件走无行李模板。
5. Web PDF 每单优先选择撤岗后的完整签单，每单一页，下载成功。
6. 发群页可勾选照片、尝试系统分享或逐张下载，并在确认“已发送”后才标记已发群。
7. Apple 浅色/深色模式、教学模式、审计留痕、诊断日志均可使用。
