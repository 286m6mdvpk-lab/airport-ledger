# Flutter Web + PWA：GitHub Pages 部署与验收

当前 Flutter stable 已弃用默认缓存 worker，默认生成的文件会自我注销。因此项目在
构建后运行 `tool/generate_web_pwa.dart`，重新生成同名
`build/web/flutter_service_worker.js`，缓存 PWA 壳、Web SQLite 运行时与界面资源。
`web/sqlite3.wasm` 与 `web/sqflite_sw.js` 已随项目提交，构建时会被复制到
`build/web` 根目录。

## 自动部署

工作流：`.github/workflows/deploy-pages.yml`

触发条件：

- push 到 `main`；
- 在 Actions 页面手动执行 `workflow_dispatch`。

构建命令为：

```bash
flutter build web --release --no-web-resources-cdn --base-href "/<repo-name>/"
powershell -ExecutionPolicy Bypass -File tool/sync_web_main_runtime.ps1
dart run tool/generate_web_pwa.dart
```

工作流使用实际仓库名生成 `<repo-name>`，并检查 `index.html`、
`flutter_service_worker.js`、`manifest.json`、`sqlite3.wasm` 与
`sqflite_sw.js` 是否存在，随后上传 `build/web` 并通过
`actions/deploy-pages@v4` 发布。

CanvasKit 采用“固定提交版本的 jsDelivr + 本站回退”策略：构建前先探测 CanvasKit 资源提交对应的
jsDelivr 资源，可用时加速国内网络首次启动；探测失败时自动改用 GitHub Pages
同源的 `canvaskit/`。实际使用到的 CanvasKit JS/WASM 会在启动后写入 PWA 缓存，
后续可离线启动；Service Worker 安装阶段不再重复下载全部浏览器变体。

`main.dart.js` 同样通过当前提交版本的 jsDelivr 地址加载，探测失败时回退到
GitHub Pages 同源文件。发布前需将 `flutter build web` 生成的
`build/web/main.dart.js` 同步到 `cdn_runtime/main.dart.js` 并提交，确保加速节点中的
程序与 Pages 壳版本一致。

## 仓库一次性设置

1. 打开 GitHub 仓库的 **Settings → Pages**。
2. 将 **Build and deployment → Source** 设为 **GitHub Actions**。
3. 确认 `.github/workflows/deploy-pages.yml` 已进入默认分支。
4. 打开 **Actions → Deploy Flutter Web PWA to GitHub Pages** 查看构建与部署状态。

当前仓库的预期地址：

```text
https://286m6mdvpk-lab.github.io/airport-ledger/
```

只有 Actions 的 `deploy` job 成功且 Pages 的 environment 返回 `page_url` 后，
才能确认该地址已经真实上线。

## 首次部署验收

1. 在无痕窗口打开实际 Pages 地址，确认不会 404 或白屏。
2. 打开开发者工具 **Application → Manifest**，确认名称为“机场现场安检台账记录”，
   显示模式为 `standalone`，四个图标均可加载。
3. 在 **Application → Service Workers** 确认 `flutter_service_worker.js` 状态为
   activated and running。
4. 在 **Application → IndexedDB** 中应看到 SQLite Web 使用的数据库；新建任务、
   刷新页面后仍能找回任务。
5. 打开 Network 确认 `sqlite3.wasm`、`sqflite_sw.js`、`manifest.json` 均返回 200。
6. 在“设置与诊断”中填写 OCR Base URL、API Key 与 Model。Base URL 可填写
   `https://服务域名/v1` 或完整的 `/chat/completions` 地址。
7. 首次加载并等待缓存完成后切换到飞行模式/离线，再刷新页面验证 PWA 壳可启动。
8. iOS Safari 使用“分享 → 添加到主屏幕”后重新打开，确认以独立全屏窗口运行。

## Web 数据边界

- 任务、审计记录、诊断日志和压缩照片保存在当前浏览器 origin 的 IndexedDB；
  换浏览器、清站点数据或更换域名不会自动迁移。
- API Key 只通过设置页保存在浏览器本地，不写入源码或构建产物。公共设备不应保存
  API Key；生产环境更推荐由同源后端代理 OCR 请求，避免浏览器接触长期密钥。
- 浏览器不允许 Web 页面静默向微信发送消息，因此发群采用“复制台账 + 勾选照片 +
  系统分享/逐张下载 + 确认是否已发送”的流程。
