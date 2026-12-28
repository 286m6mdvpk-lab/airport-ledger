import http from 'node:http';
import https from 'node:https';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';
import selfsigned from 'selfsigned';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const dataDir = process.env.LEDGER_DATA_DIR
  ? path.resolve(process.env.LEDGER_DATA_DIR)
  : path.join(__dirname, 'data');
const uploadDir = path.join(dataDir, 'uploads');
const batchDir = path.join(dataDir, 'training_batches');
const webDist = path.resolve(root, 'web_pwa', 'dist');
const flutterWebDist = path.resolve(root, 'build', 'web');
const webVersionPath = path.resolve(root, 'web_pwa', 'public', 'version.json');
const port = Number(process.env.LEDGER_PORT || 8787);
const httpsPort = Number(process.env.LEDGER_HTTPS_PORT || 8443);
const certDir = path.join(dataDir, 'certs');

function readDevVars(filePath) {
  const values = {};
  try {
    for (const line of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
      const trimmed = line.trim();
      if (!trimmed || trimmed.startsWith('#') || !trimmed.includes('=')) continue;
      const index = trimmed.indexOf('=');
      values[trimmed.slice(0, index).trim()] = trimmed.slice(index + 1).trim();
    }
  } catch {
    // Local environment variables remain supported when .dev.vars is absent.
  }
  return values;
}

const localDevVars = readDevVars(path.join(root, '.dev.vars'));
function runtimeSetting(name) {
  return String(process.env[name] || localDevVars[name] || '').trim();
}

const ocrUpstreamBaseUrl = runtimeSetting('UPSTREAM_BASE_URL');
const ocrUpstreamApiKey = runtimeSetting('UPSTREAM_API_KEY');
const ocrUpstreamModel = runtimeSetting('UPSTREAM_MODEL');

for (const dir of [dataDir, uploadDir, batchDir, certDir]) fs.mkdirSync(dir, { recursive: true });

const db = new DatabaseSync(path.join(dataDir, 'ledger.sqlite'));
db.exec(`
  PRAGMA journal_mode = WAL;
  PRAGMA foreign_keys = ON;
  CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    username TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL DEFAULT '',
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'staff',
    active INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL
  );
  CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
  );
  CREATE TABLE IF NOT EXISTS tasks (
    id TEXT PRIMARY KEY,
    owner_id INTEGER NOT NULL,
    submitted INTEGER NOT NULL DEFAULT 0,
    task_json TEXT NOT NULL,
    updated_at INTEGER NOT NULL,
    received_at INTEGER NOT NULL,
    FOREIGN KEY(owner_id) REFERENCES users(id)
  );
  CREATE TABLE IF NOT EXISTS task_photos (
    id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    file_path TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
  );
  CREATE TABLE IF NOT EXISTS corrections (
    id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL,
    photo_id TEXT NOT NULL DEFAULT '',
    operator_id INTEGER NOT NULL,
    operator_name TEXT NOT NULL DEFAULT '',
    original_json TEXT NOT NULL,
    corrected_json TEXT NOT NULL,
    changed_fields_json TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    photo_path TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL,
    reviewed_at INTEGER,
    reviewed_by INTEGER,
    batch_id TEXT
  );
  CREATE TABLE IF NOT EXISTS training_jobs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL DEFAULT 'queued',
    sample_count INTEGER NOT NULL,
    batch_path TEXT NOT NULL,
    trigger_source TEXT NOT NULL DEFAULT 'automatic',
    created_at INTEGER NOT NULL,
    started_at INTEGER,
    finished_at INTEGER,
    message TEXT NOT NULL DEFAULT ''
  );
  CREATE TABLE IF NOT EXISTS ocr_benchmarks (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL,
    operator_name TEXT NOT NULL,
    device_label TEXT NOT NULL,
    user_agent TEXT NOT NULL,
    duration_ms INTEGER NOT NULL,
    region_count INTEGER NOT NULL,
    heap_before INTEGER,
    heap_after INTEGER,
    created_at INTEGER NOT NULL
  );
`);
const correctionColumns = db.prepare(`PRAGMA table_info(corrections)`).all();
if (!correctionColumns.some((column) => column.name === 'batch_id')) {
  db.exec(`ALTER TABLE corrections ADD COLUMN batch_id TEXT`);
}

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const hash = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function verifyPassword(password, stored) {
  const [salt, expected] = stored.split(':');
  if (!salt || !expected) return false;
  const actual = crypto.scryptSync(password, salt, 64);
  const expectedBuffer = Buffer.from(expected, 'hex');
  return actual.length === expectedBuffer.length && crypto.timingSafeEqual(actual, expectedBuffer);
}

function tokenHash(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function publicUser(row) {
  return {
    id: Number(row.id),
    username: row.username,
    displayName: row.display_name,
    role: row.role,
    active: Boolean(row.active),
  };
}

const adminCount = db.prepare(`SELECT COUNT(*) AS count FROM users`).get().count;
if (Number(adminCount) === 0) {
  const username = process.env.LEDGER_ADMIN_USER || 'admin';
  const password = process.env.LEDGER_ADMIN_PASSWORD || 'Ledger-2026!';
  db.prepare(`
    INSERT INTO users(username, display_name, password_hash, role, active, created_at)
    VALUES (?, ?, ?, 'admin', 1, ?)
  `).run(username, '区域二大队四中队', hashPassword(password), Date.now());
  fs.writeFileSync(
    path.join(dataDir, 'initial-admin.txt'),
    `首次管理员账号：${username}\n首次管理员密码：${password}\n请在首次登录后妥善保管，不要发送到群聊。\n`,
    'utf8',
  );
  console.log(`[初始化] 管理员账号 ${username} 已创建，初始密码见 ${path.join(dataDir, 'initial-admin.txt')}`);
}

function sendJson(response, status, body) {
  const text = JSON.stringify(body);
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(text),
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': response.req?.headers.origin || '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-App-Token',
    'Access-Control-Allow-Methods': 'GET,POST,PUT,PATCH,DELETE,OPTIONS',
    'Access-Control-Allow-Private-Network': 'true',
    'Access-Control-Allow-Local-Network': 'true',
    Vary: 'Origin, Access-Control-Request-Private-Network, Access-Control-Request-Local-Network',
  });
  response.end(text);
}

function sendError(response, status, message) {
  sendJson(response, status, { error: message });
}

async function readJson(request, maxBytes = 14 * 1024 * 1024) {
  const chunks = [];
  let total = 0;
  for await (const chunk of request) {
    total += chunk.length;
    if (total > maxBytes) throw Object.assign(new Error('上传内容过大'), { status: 413 });
    chunks.push(chunk);
  }
  if (!chunks.length) return {};
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw Object.assign(new Error('请求 JSON 格式错误'), { status: 400 });
  }
}

function currentUser(request) {
  const authorization = request.headers.authorization || '';
  if (!authorization.startsWith('Bearer ')) return null;
  const hashed = tokenHash(authorization.slice(7));
  const row = db.prepare(`
    SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id
    WHERE s.token_hash = ? AND s.expires_at > ? AND u.active = 1
  `).get(hashed, Date.now());
  return row ? publicUser(row) : null;
}

function requireUser(request, response, admin = false) {
  const user = currentUser(request);
  if (!user) {
    sendError(response, 401, '登录已失效，请重新登录');
    return null;
  }
  if (admin && user.role !== 'admin') {
    sendError(response, 403, '仅管理员可执行此操作');
    return null;
  }
  return user;
}

function saveDataUrl(dataUrl, prefix) {
  if (typeof dataUrl !== 'string') return '';
  const match = dataUrl.match(/^data:image\/(?:jpeg|jpg|png|webp);base64,(.+)$/);
  if (!match) return '';
  const buffer = Buffer.from(match[1], 'base64');
  if (buffer.length > 8 * 1024 * 1024) throw Object.assign(new Error('单张照片超过 8MB'), { status: 413 });
  const fileName = `${prefix}_${Date.now()}_${crypto.randomBytes(4).toString('hex')}.jpg`;
  const target = path.join(uploadDir, fileName);
  fs.writeFileSync(target, buffer);
  return target;
}

function readTask(row) {
  const task = JSON.parse(row.task_json);
  task.ownerId = Number(row.owner_id);
  task.submitted = Boolean(row.submitted);
  task.serverReceivedAt = Number(row.received_at);
  task.ownerName = row.display_name || row.username || '';
  return task;
}

function parseJsonArray(value) {
  try {
    const parsed = JSON.parse(value);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function createTrainingBatch({ force = false, triggerSource = 'automatic' } = {}) {
  const minimum = Number(process.env.LEDGER_TRAIN_BATCH_SIZE || 20);
  const rows = db.prepare(`
    SELECT * FROM corrections
    WHERE status = 'approved' AND (batch_id IS NULL OR batch_id = '')
    ORDER BY created_at ASC
  `).all();
  if (!rows.length) {
    if (force) throw Object.assign(new Error('没有尚未进入批次的审核通过样本'), { status: 400 });
    return null;
  }
  if (!force && rows.length < minimum) return null;

  const batchId = `batch_${new Date().toISOString().replace(/[-:.TZ]/g, '').slice(0, 14)}_${crypto.randomBytes(2).toString('hex')}`;
  const dir = path.join(batchDir, batchId);
  fs.mkdirSync(dir, { recursive: true });
  const lines = rows.map((row) => ({
    id: row.id,
    taskId: row.task_id,
    photoPath: row.photo_path,
    original: JSON.parse(row.original_json),
    corrected: JSON.parse(row.corrected_json),
    changedFields: parseJsonArray(row.changed_fields_json),
    operator: row.operator_name,
    createdAt: Number(row.created_at),
  }));
  const target = path.join(dir, 'corrections.jsonl');
  fs.writeFileSync(target, lines.map((line) => JSON.stringify(line)).join('\n') + '\n', 'utf8');
  fs.writeFileSync(
    path.join(dir, 'README.txt'),
    '自动训练调度批次。必须先进入训练队列，再转换为固定字段数据集；独立测试达标后才能启用新模型。\n',
    'utf8',
  );
  const update = db.prepare(`UPDATE corrections SET batch_id = ? WHERE id = ?`);
  for (const row of rows) update.run(batchId, row.id);
  db.prepare(`
    INSERT INTO training_jobs(batch_id, status, sample_count, batch_path, trigger_source, created_at, message)
    VALUES (?, 'queued', ?, ?, ?, ?, ?)
  `).run(
    batchId,
    lines.length,
    target,
    triggerSource,
    Date.now(),
    `等待训练工作器执行：${target}`,
  );
  console.log(`[训练调度] 已创建批次 ${batchId}，样本 ${lines.length}，状态 queued`);
  return { batchId, sampleCount: lines.length, path: target };
}

const mimeTypes = new Map([
  ['.html', 'text/html; charset=utf-8'],
  ['.js', 'text/javascript; charset=utf-8'],
  ['.css', 'text/css; charset=utf-8'],
  ['.json', 'application/json; charset=utf-8'],
  ['.webmanifest', 'application/manifest+json; charset=utf-8'],
  ['.wasm', 'application/wasm'],
  ['.onnx', 'application/octet-stream'],
  ['.txt', 'text/plain; charset=utf-8'],
  ['.png', 'image/png'],
  ['.jpg', 'image/jpeg'],
  ['.svg', 'image/svg+xml'],
]);

function localAddresses() {
  const values = [];
  for (const entries of Object.values(os.networkInterfaces())) {
    for (const entry of entries || []) {
      if (entry.family === 'IPv4' && !entry.internal) values.push(entry.address);
    }
  }
  return Array.from(new Set(values));
}

const addresses = localAddresses();
const certPath = path.join(certDir, 'airport-ledger.crt');
const keyPath = path.join(certDir, 'airport-ledger.key');

function certificateCoversCurrentAddresses() {
  if (!fs.existsSync(certPath) || !fs.existsSync(keyPath)) return false;
  try {
    const certificate = new crypto.X509Certificate(fs.readFileSync(certPath));
    const subjectAltName = certificate.subjectAltName || '';
    return addresses.every((address) =>
      subjectAltName.includes(`IP Address:${address}`),
    );
  } catch {
    return false;
  }
}

if (!certificateCoversCurrentAddresses()) {
  const altNames = [
    { type: 2, value: 'localhost' },
    { type: 7, ip: '127.0.0.1' },
    ...addresses.map((ip) => ({ type: 7, ip })),
  ];
  const pems = await selfsigned.generate(
    [{ name: 'commonName', value: 'Airport Ledger Local CA' }],
    {
      keySize: 2048,
      days: 3650,
      algorithm: 'sha256',
      extensions: [
        { name: 'basicConstraints', cA: true },
        { name: 'keyUsage', keyCertSign: true, digitalSignature: true, keyEncipherment: true },
        { name: 'subjectAltName', altNames },
      ],
    },
  );
  fs.writeFileSync(certPath, pems.cert, 'utf8');
  fs.writeFileSync(keyPath, pems.private, 'utf8');
  console.log(`[证书] 已按当前局域网地址重新生成本地 HTTPS 证书：${certPath}`);
}

function certificateHelpPage() {
  const links = addresses.map((ip) => `<li><a href="https://${ip}:${httpsPort}">https://${ip}:${httpsPort}</a></li>`).join('');
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>现场安检台账证书安装</title><style>body{font-family:-apple-system,"PingFang SC",sans-serif;background:#edf6ff;color:#172033;padding:24px;line-height:1.7}.card{max-width:680px;margin:auto;background:white;border-radius:20px;padding:24px;box-shadow:0 12px 32px #2342}a,button{display:block;text-align:center;background:#1f6fd1;color:white;text-decoration:none;border-radius:12px;padding:13px;margin:10px 0}code{background:#eef2f7;padding:3px 6px;border-radius:5px}</style></head><body><div class="card"><h1>现场安检台账 · 离线网页安装</h1><p>手机必须先安装并信任本机证书，才能在飞行模式下使用网页、离线 OCR 和主屏幕应用。</p><a href="/airport-ledger-ca.crt">1. 下载证书</a><p><b>iPhone：</b>下载后到“设置 → 已下载描述文件”安装，再到“设置 → 通用 → 关于本机 → 证书信任设置”开启完全信任。</p><p><b>安卓：</b>下载后到“设置 → 安全 → 加密与凭据 → 安装 CA 证书”。</p><p>安装完成后打开：</p><ul>${links}</ul></div></body></html>`;
}

function serveStatic(request, response, pathname, baseDir = webDist) {
  let relative = pathname === '/' ? 'index.html' : pathname.replace(/^\/+/, '');
  let target = path.resolve(baseDir, relative);
  if (!target.startsWith(baseDir)) {
    sendError(response, 403, '禁止访问');
    return;
  }
  if (!fs.existsSync(target) || fs.statSync(target).isDirectory()) {
    const fallback = path.join(baseDir, 'index.html');
    if (fs.existsSync(fallback)) target = fallback;
    else {
      sendError(response, 404, '网页版尚未构建，请先运行 npm run build');
      return;
    }
  }
  const stat = fs.statSync(target);
  response.writeHead(200, {
    'Content-Type': mimeTypes.get(path.extname(target).toLowerCase()) || 'application/octet-stream',
    'Content-Length': stat.size,
    'Cache-Control': path.basename(target).startsWith('index') ? 'no-cache' : 'public, max-age=3600',
  });
  fs.createReadStream(target).pipe(response);
}

const OCR_REQUIRED_FIELDS = [
  'airline',
  'flightDate',
  'flightNo',
  'aircraftNo',
  'gate',
  'baggageCount',
  'staffCount',
  'securityStaff',
  'groundStaff',
  'carrierRep',
  'remark',
];
const OCR_TOTAL_BUDGET_MS = 29000;
const OCR_FAST_ATTEMPT_MS = 10000;
const OCR_RETRY_CAP_MS = 20000;

function ocrUpstreamEndpoint(baseUrl) {
  const normalized = String(baseUrl || '').trim().replace(/\/+$/, '');
  if (!normalized) return '';
  return normalized.endsWith('/chat/completions')
    ? normalized
    : `${normalized}/chat/completions`;
}

function ocrMessageContent(responseJson) {
  const content = responseJson?.choices?.[0]?.message?.content;
  if (typeof content === 'string') return content;
  if (Array.isArray(content)) {
    return content
      .map((item) => (typeof item?.text === 'string' ? item.text : ''))
      .join('');
  }
  return '';
}

function parseOcrVisionContent(content) {
  let normalized = String(content || '').trim();
  if (!normalized) return null;
  normalized = normalized
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/\s*```$/, '');
  try {
    const parsed = JSON.parse(normalized);
    return parsed && typeof parsed === 'object' && !Array.isArray(parsed)
      ? parsed
      : null;
  } catch {
    const start = normalized.indexOf('{');
    const end = normalized.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      const parsed = JSON.parse(normalized.slice(start, end + 1));
      return parsed && typeof parsed === 'object' && !Array.isArray(parsed)
        ? parsed
        : null;
    } catch {
      return null;
    }
  }
}

function hasCompleteOcrFields(responseJson) {
  const fields = parseOcrVisionContent(ocrMessageContent(responseJson));
  return Boolean(
    fields &&
      OCR_REQUIRED_FIELDS.every((field) =>
        Object.prototype.hasOwnProperty.call(fields, field),
      ),
  );
}

async function requestOcrUpstream({
  endpoint,
  body,
  enableThinking,
  timeoutMs,
}) {
  const payload = {
    ...body,
    model: ocrUpstreamModel,
    stream: false,
    enable_thinking: enableThinking,
  };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const upstreamResponse = await fetch(endpoint, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${ocrUpstreamApiKey}`,
        'content-type': 'application/json; charset=utf-8',
        accept: 'application/json',
      },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    const responseText = await upstreamResponse.text();
    let responseJson = null;
    try {
      responseJson = JSON.parse(responseText);
    } catch {
      responseJson = null;
    }
    return {
      ok: upstreamResponse.ok,
      status: upstreamResponse.status,
      responseJson,
      responseText,
      timedOut: false,
      transportError: false,
    };
  } catch (error) {
    const timedOut =
      error?.name === 'TimeoutError' || error?.name === 'AbortError';
    return {
      ok: false,
      status: timedOut ? 504 : 502,
      responseJson: null,
      responseText: '',
      timedOut,
      transportError: true,
    };
  } finally {
    clearTimeout(timer);
  }
}

function sendOcrUpstreamFailure(response, attempt) {
  const upstreamMessage =
    attempt.responseJson?.error?.message ||
    attempt.responseJson?.message ||
    `上游视觉模型请求失败（HTTP ${attempt.status}）`;
  sendJson(response, attempt.status, {
    error: String(upstreamMessage),
    code: attempt.transportError
      ? attempt.timedOut
        ? 'upstream_timeout'
        : 'upstream_unreachable'
      : 'upstream_error',
    upstreamStatus: attempt.status,
  });
}

async function handleOcrProxy(request, response) {
  if (!ocrUpstreamBaseUrl || !ocrUpstreamApiKey || !ocrUpstreamModel) {
    sendJson(response, 500, {
      error: '本机 OCR 中转尚未配置 UPSTREAM_BASE_URL、UPSTREAM_API_KEY、UPSTREAM_MODEL',
      code: 'relay_not_configured',
    });
    return;
  }
  const body = await readJson(request, 14 * 1024 * 1024);
  if (!body || typeof body !== 'object' || !Array.isArray(body.messages)) {
    sendJson(response, 400, {
      error: '请求体必须包含 messages 数组',
      code: 'messages_required',
    });
    return;
  }

  // Image base64 is only kept in memory for forwarding and is never logged or
  // persisted by this relay.
  const endpoint = ocrUpstreamEndpoint(ocrUpstreamBaseUrl);
  const startedAt = Date.now();
  const remainingBudget = () =>
    Math.max(0, OCR_TOTAL_BUDGET_MS - (Date.now() - startedAt) - 500);

  const fastAttempt = await requestOcrUpstream({
    endpoint,
    body,
    enableThinking: false,
    timeoutMs: Math.min(OCR_FAST_ATTEMPT_MS, remainingBudget()),
  });
  if (fastAttempt.ok && hasCompleteOcrFields(fastAttempt.responseJson)) {
    sendJson(response, fastAttempt.status, fastAttempt.responseJson);
    return;
  }
  if (
    !fastAttempt.transportError &&
    [400, 401, 403, 404].includes(fastAttempt.status)
  ) {
    sendOcrUpstreamFailure(response, fastAttempt);
    return;
  }

  const retryBudget = Math.min(OCR_RETRY_CAP_MS, remainingBudget());
  if (retryBudget >= 1000) {
    const accurateAttempt = await requestOcrUpstream({
      endpoint,
      body,
      enableThinking: true,
      timeoutMs: retryBudget,
    });
    if (
      accurateAttempt.ok &&
      hasCompleteOcrFields(accurateAttempt.responseJson)
    ) {
      sendJson(response, accurateAttempt.status, accurateAttempt.responseJson);
      return;
    }
    if (fastAttempt.ok && fastAttempt.responseJson) {
      sendJson(response, fastAttempt.status, fastAttempt.responseJson);
      return;
    }
    if (!accurateAttempt.ok) {
      sendOcrUpstreamFailure(response, accurateAttempt);
      return;
    }
    sendJson(response, 502, {
      error: '上游视觉模型返回的字段不完整',
      code: 'vision_json_incomplete',
    });
    return;
  }

  if (fastAttempt.ok && fastAttempt.responseJson) {
    sendJson(response, fastAttempt.status, fastAttempt.responseJson);
    return;
  }
  if (fastAttempt.transportError) {
    sendJson(response, fastAttempt.status, {
      error: fastAttempt.timedOut
        ? '上游视觉模型响应超时'
        : '无法连接上游视觉模型服务',
      code: fastAttempt.timedOut ? 'upstream_timeout' : 'upstream_unreachable',
    });
    return;
  }
  sendOcrUpstreamFailure(response, fastAttempt);
}

async function handleRequest(request, response) {
  try {
    const url = new URL(request.url || '/', `http://${request.headers.host || 'localhost'}`);
    const secure = Boolean(request.socket.encrypted);
    if (url.pathname === '/airport-ledger-ca.crt') {
      response.writeHead(200, {
        'Content-Type': 'application/x-x509-ca-cert',
        'Content-Disposition': 'attachment; filename="airport-ledger-ca.crt"',
        'Content-Length': fs.statSync(certPath).size,
      });
      fs.createReadStream(certPath).pipe(response);
      return;
    }
    if (!secure && url.pathname === '/') {
      const page = certificateHelpPage();
      response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Content-Length': Buffer.byteLength(page) });
      response.end(page);
      return;
    }
    if (url.pathname.startsWith('/api/')) await handleApi(request, response, url);
    else if (url.pathname === '/airport-ledger') {
      response.writeHead(302, { Location: '/airport-ledger/' });
      response.end();
    } else if (url.pathname.startsWith('/airport-ledger/')) {
      if (!fs.existsSync(path.join(flutterWebDist, 'index.html'))) {
        sendError(response, 503, 'Flutter 网页尚未构建，请先运行 flutter build web');
        return;
      }
      const relative = url.pathname.slice('/airport-ledger/'.length) || 'index.html';
      serveStatic(request, response, relative, flutterWebDist);
    } else serveStatic(request, response, url.pathname);
  } catch (error) {
    console.error(error);
    if (!response.headersSent) sendError(response, error.status || 500, error.message || '服务器内部错误');
    else response.end();
  }
}

async function handleApi(request, response, url) {
  const method = request.method || 'GET';
  const pathname = url.pathname;
  if (method === 'OPTIONS') {
    response.writeHead(204, {
      'Access-Control-Allow-Origin': request.headers.origin || '*',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-App-Token',
      'Access-Control-Allow-Methods': 'GET,POST,PUT,PATCH,DELETE,OPTIONS',
      'Access-Control-Allow-Private-Network': 'true',
      'Access-Control-Allow-Local-Network': 'true',
      Vary: 'Origin, Access-Control-Request-Private-Network, Access-Control-Request-Local-Network',
    });
    response.end();
    return;
  }
  if (pathname === '/api/health' && method === 'GET') {
    let webVersion = '';
    try {
      webVersion = JSON.parse(fs.readFileSync(webVersionPath, 'utf8')).version || '';
    } catch {
      webVersion = '';
    }
    sendJson(response, 200, { ok: true, version: '1.0.0', webVersion, time: Date.now() });
    return;
  }
  if (pathname === '/api/ocr/health' && method === 'GET') {
    sendJson(response, 200, {
      ok: true,
      service: 'airport-ocr-local-relay',
      model: ocrUpstreamModel,
      upstreamConfigured: Boolean(
        ocrUpstreamBaseUrl && ocrUpstreamApiKey && ocrUpstreamModel,
      ),
    });
    return;
  }
  if (
    (pathname === '/api/ocr' || pathname === '/api/ocr/chat/completions') &&
    method === 'POST'
  ) {
    await handleOcrProxy(request, response);
    return;
  }
  if (pathname === '/api/login' && method === 'POST') {
    const body = await readJson(request);
    const row = db.prepare(`SELECT * FROM users WHERE username = ?`).get(String(body.username || '').trim());
    if (!row || !row.active || !verifyPassword(String(body.password || ''), row.password_hash)) {
      sendError(response, 401, '账号或密码错误');
      return;
    }
    const token = crypto.randomBytes(32).toString('hex');
    const now = Date.now();
    db.prepare(`INSERT INTO sessions(token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)`)
      .run(tokenHash(token), row.id, now, now + 30 * 24 * 60 * 60 * 1000);
    sendJson(response, 200, { token, user: publicUser(row) });
    return;
  }
  if (pathname === '/api/logout' && method === 'POST') {
    const authorization = request.headers.authorization || '';
    if (authorization.startsWith('Bearer ')) {
      db.prepare(`DELETE FROM sessions WHERE token_hash = ?`).run(tokenHash(authorization.slice(7)));
    }
    response.writeHead(204);
    response.end();
    return;
  }
  if (pathname === '/api/admin/users') {
    const user = requireUser(request, response, true);
    if (!user) return;
    if (method === 'GET') {
      const rows = db.prepare(`SELECT * FROM users ORDER BY role DESC, id ASC`).all();
      sendJson(response, 200, rows.map(publicUser));
      return;
    }
    if (method === 'POST') {
      const body = await readJson(request);
      const username = String(body.username || '').trim();
      const password = String(body.password || '');
      const displayName = String(body.displayName || '').trim();
      if (!/^[a-zA-Z0-9_.-]{3,32}$/.test(username)) return sendError(response, 400, '账号需为 3–32 位字母、数字、点或下划线');
      if (password.length < 6) return sendError(response, 400, '密码至少 6 位');
      try {
        const result = db.prepare(`
          INSERT INTO users(username, display_name, password_hash, role, active, created_at)
          VALUES (?, ?, ?, 'staff', 1, ?)
        `).run(username, displayName || username, hashPassword(password), Date.now());
        const created = db.prepare(`SELECT * FROM users WHERE id = ?`).get(result.lastInsertRowid);
        sendJson(response, 201, publicUser(created));
      } catch (error) {
        if (String(error).includes('UNIQUE')) sendError(response, 409, '账号已存在');
        else throw error;
      }
      return;
    }
  }
  const userMatch = pathname.match(/^\/api\/admin\/users\/(\d+)$/);
  if (userMatch) {
    const user = requireUser(request, response, true);
    if (!user) return;
    const id = Number(userMatch[1]);
    const existing = db.prepare(`SELECT * FROM users WHERE id = ?`).get(id);
    if (!existing) return sendError(response, 404, '账号不存在');
    if (method === 'PATCH') {
      const body = await readJson(request);
      const displayName = body.displayName == null ? existing.display_name : String(body.displayName).trim();
      const active = body.active == null ? existing.active : body.active ? 1 : 0;
      const password = body.password == null ? existing.password_hash : hashPassword(String(body.password));
      if (id === user.id && active === 0) return sendError(response, 400, '不能停用当前管理员账号');
      db.prepare(`UPDATE users SET display_name = ?, active = ?, password_hash = ? WHERE id = ?`)
        .run(displayName || existing.username, active, password, id);
      if (body.password != null) db.prepare(`DELETE FROM sessions WHERE user_id = ? AND user_id != ?`).run(id, user.id);
      const updated = db.prepare(`SELECT * FROM users WHERE id = ?`).get(id);
      sendJson(response, 200, publicUser(updated));
      return;
    }
    if (method === 'DELETE') {
      if (id === user.id) return sendError(response, 400, '不能删除当前管理员账号');
      const taskCount = db.prepare(`SELECT COUNT(*) AS count FROM tasks WHERE owner_id = ?`).get(id).count;
      if (Number(taskCount) > 0) {
        db.prepare(`UPDATE users SET active = 0 WHERE id = ?`).run(id);
        sendJson(response, 200, { disabled: true });
      } else {
        db.prepare(`DELETE FROM users WHERE id = ?`).run(id);
        response.writeHead(204);
        response.end();
      }
      return;
    }
  }
  if (pathname === '/api/tasks' && method === 'GET') {
    const user = requireUser(request, response);
    if (!user) return;
    const rows = user.role === 'admin'
      ? db.prepare(`
          SELECT t.*, u.username, u.display_name FROM tasks t
          JOIN users u ON u.id = t.owner_id
          ORDER BY t.received_at DESC
        `).all()
      : db.prepare(`
          SELECT t.*, u.username, u.display_name FROM tasks t
          JOIN users u ON u.id = t.owner_id
          WHERE t.owner_id = ? ORDER BY t.updated_at DESC
        `).all(user.id);
    const tasks = rows.map(readTask).sort((a, b) => {
      const dateA = Number(a.notifyTime || a.createdAt || 0);
      const dateB = Number(b.notifyTime || b.createdAt || 0);
      if (dateB !== dateA) return dateB - dateA;
      return Number(b.updatedAt || 0) - Number(a.updatedAt || 0);
    });
    sendJson(response, 200, tasks);
    return;
  }
  const taskMatch = pathname.match(/^\/api\/tasks\/([^/]+)$/);
  if (taskMatch && method === 'PUT') {
    const user = requireUser(request, response);
    if (!user) return;
    const taskId = decodeURIComponent(taskMatch[1]);
    const body = await readJson(request);
    const task = body.task;
    if (!task || task.id !== taskId) return sendError(response, 400, '任务数据与编号不一致');
    const existing = db.prepare(`SELECT * FROM tasks WHERE id = ?`).get(taskId);
    if (existing && Number(existing.owner_id) !== user.id && user.role !== 'admin') {
      return sendError(response, 403, '不能修改其他账号的任务');
    }
    const ownerId = existing ? Number(existing.owner_id) : user.id;
    const submitted = Boolean(task.leaveTime);
    const storedTask = { ...task, ownerId, submitted, updatedAt: task.updatedAt || Date.now() };
    db.prepare(`
      INSERT INTO tasks(id, owner_id, submitted, task_json, updated_at, received_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        task_json = excluded.task_json,
        updated_at = excluded.updated_at,
        received_at = excluded.received_at,
        submitted = excluded.submitted
    `).run(
      taskId,
      ownerId,
      submitted ? 1 : 0,
      JSON.stringify(storedTask),
      storedTask.updatedAt,
      Date.now(),
    );
    const photos = Array.isArray(body.photos) ? body.photos : [];
    for (const photo of photos) {
      if (!photo?.id || !photo?.dataUrl) continue;
      const old = db.prepare(`SELECT file_path FROM task_photos WHERE id = ?`).get(photo.id);
      const filePath = old?.file_path || saveDataUrl(photo.dataUrl, `task_${taskId}_${photo.id}`);
      if (filePath) {
        db.prepare(`
          INSERT OR REPLACE INTO task_photos(id, task_id, kind, file_path, created_at)
          VALUES (?, ?, ?, ?, ?)
        `).run(photo.id, taskId, photo.kind || 'sign', filePath, Date.now());
      }
    }
    sendJson(response, 200, { id: taskId, receivedAt: Date.now() });
    return;
  }
  if (pathname === '/api/corrections' && method === 'POST') {
    const user = requireUser(request, response);
    if (!user) return;
    const body = await readJson(request);
    if (!body.id || !body.original || !body.corrected) return sendError(response, 400, '纠错样本不完整');
    let photoPath = '';
    if (body.photoDataUrl) photoPath = saveDataUrl(body.photoDataUrl, `correction_${body.id}`);
    db.prepare(`
      INSERT OR REPLACE INTO corrections(
        id, task_id, photo_id, operator_id, operator_name, original_json, corrected_json,
        changed_fields_json, status, photo_path, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?)
    `).run(
      body.id,
      body.taskId || '',
      body.photoId || '',
      user.id,
      user.displayName || user.username,
      JSON.stringify(body.original),
      JSON.stringify(body.corrected),
      JSON.stringify(body.changedFields || []),
      photoPath,
      body.createdAt || Date.now(),
    );
    sendJson(response, 201, { id: body.id });
    return;
  }
  if (pathname === '/api/admin/corrections' && method === 'GET') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const rows = db.prepare(`SELECT * FROM corrections ORDER BY created_at DESC`).all();
    sendJson(response, 200, rows.map((row) => ({
      id: row.id,
      taskId: row.task_id,
      photoId: row.photo_id,
      original: JSON.parse(row.original_json),
      corrected: JSON.parse(row.corrected_json),
      changedFields: parseJsonArray(row.changed_fields_json),
      operatorId: Number(row.operator_id),
      operatorName: row.operator_name,
      createdAt: Number(row.created_at),
      status: row.status,
      uploaded: true,
      photoUrl: row.photo_path ? `/api/photos/corrections/${encodeURIComponent(row.id)}` : undefined,
    })));
    return;
  }
  const correctionMatch = pathname.match(/^\/api\/admin\/corrections\/([^/]+)$/);
  if (correctionMatch && method === 'PATCH') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const body = await readJson(request);
    if (!['approved', 'rejected', 'pending'].includes(body.status)) return sendError(response, 400, '状态不正确');
    db.prepare(`UPDATE corrections SET status = ?, reviewed_at = ?, reviewed_by = ? WHERE id = ?`)
      .run(body.status, Date.now(), user.id, decodeURIComponent(correctionMatch[1]));
    if (body.status === 'approved') {
      createTrainingBatch({ force: false, triggerSource: 'automatic_review' });
    }
    response.writeHead(204);
    response.end();
    return;
  }
  if (pathname === '/api/admin/training-batches' && method === 'POST') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const batch = createTrainingBatch({ force: true, triggerSource: 'admin_manual' });
    sendJson(response, 201, batch);
    return;
  }
  if (pathname === '/api/admin/training-jobs' && method === 'GET') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const rows = db.prepare(`SELECT * FROM training_jobs ORDER BY id DESC LIMIT 50`).all();
    sendJson(response, 200, rows.map((row) => ({
      id: Number(row.id),
      batchId: row.batch_id,
      status: row.status,
      sampleCount: Number(row.sample_count),
      batchPath: row.batch_path,
      triggerSource: row.trigger_source,
      createdAt: Number(row.created_at),
      message: row.message,
    })));
    return;
  }
  if (pathname === '/api/ocr-benchmarks' && method === 'POST') {
    const user = requireUser(request, response);
    if (!user) return;
    const body = await readJson(request);
    const duration = Math.max(0, Math.round(Number(body.durationMs || 0)));
    const regions = Math.max(0, Math.round(Number(body.regionCount || 0)));
    db.prepare(`
      INSERT INTO ocr_benchmarks(
        user_id, operator_name, device_label, user_agent, duration_ms, region_count,
        heap_before, heap_after, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(
      user.id,
      user.displayName || user.username,
      String(body.deviceLabel || '未知设备'),
      String(body.userAgent || ''),
      duration,
      regions,
      body.heapBefore == null ? null : Number(body.heapBefore),
      body.heapAfter == null ? null : Number(body.heapAfter),
      Date.now(),
    );
    sendJson(response, 201, { saved: true });
    return;
  }
  if (pathname === '/api/admin/ocr-benchmarks' && method === 'GET') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const rows = db.prepare(`SELECT * FROM ocr_benchmarks ORDER BY id DESC LIMIT 50`).all();
    sendJson(response, 200, rows.map((row) => ({
      id: Number(row.id),
      operatorName: row.operator_name,
      deviceLabel: row.device_label,
      userAgent: row.user_agent,
      durationMs: Number(row.duration_ms),
      regionCount: Number(row.region_count),
      heapBefore: row.heap_before == null ? null : Number(row.heap_before),
      heapAfter: row.heap_after == null ? null : Number(row.heap_after),
      createdAt: Number(row.created_at),
    })));
    return;
  }
  const correctionPhotoMatch = pathname.match(/^\/api\/photos\/corrections\/([^/]+)$/);
  if (correctionPhotoMatch && method === 'GET') {
    const user = requireUser(request, response, true);
    if (!user) return;
    const row = db.prepare(`SELECT photo_path FROM corrections WHERE id = ?`).get(decodeURIComponent(correctionPhotoMatch[1]));
    if (!row?.photo_path || !fs.existsSync(row.photo_path)) throw Object.assign(new Error('照片不存在'), { status: 404 });
    response.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'private, max-age=3600' });
    fs.createReadStream(row.photo_path).pipe(response);
    return;
  }
  sendError(response, 404, '接口不存在');
}

const server = http.createServer(handleRequest);
const secureServer = https.createServer(
  {
    key: fs.readFileSync(keyPath),
    cert: fs.readFileSync(certPath),
  },
  handleRequest,
);
createTrainingBatch({ force: false, triggerSource: 'startup_scan' });

server.listen(port, '0.0.0.0', () => {
  console.log(`现场安检台账服务已启动：http://localhost:${port}`);
  for (const address of addresses) console.log(`证书安装入口：http://${address}:${port}`);
  console.log(`网页目录：${webDist}`);
  console.log(`数据目录：${dataDir}`);
});

secureServer.listen(httpsPort, '0.0.0.0', () => {
  console.log(`离线网页 HTTPS：https://localhost:${httpsPort}`);
  for (const address of addresses) console.log(`手机同一 Wi-Fi 离线网页：https://${address}:${httpsPort}`);
});
