import ocrWorker from "../cloudflare-worker/worker.js";
import { scryptAsync } from "@noble/hashes/scrypt";
import { synthesizeEdgeSpeech } from "./edge-tts-worker.js";

const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};
const SESSION_SECONDS = 30 * 24 * 60 * 60;

function corsHeaders(request) {
  return {
    "access-control-allow-origin": request.headers.get("origin") || "*",
    "access-control-allow-methods": "GET,POST,PUT,PATCH,DELETE,OPTIONS",
    "access-control-allow-headers": "Content-Type, Authorization, X-App-Token",
    "access-control-max-age": "86400",
    vary: "Origin",
  };
}

function jsonResponse(request, status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...JSON_HEADERS, ...corsHeaders(request) },
  });
}

function errorResponse(request, status, message) {
  return jsonResponse(request, status, { error: message });
}

async function readJson(request, maxBytes = 14 * 1024 * 1024) {
  const text = await request.text();
  if (new TextEncoder().encode(text).length > maxBytes) {
    throw Object.assign(new Error("上传内容过大"), { status: 413 });
  }
  if (!text) return {};
  try {
    return JSON.parse(text);
  } catch {
    throw Object.assign(new Error("请求 JSON 格式错误"), { status: 400 });
  }
}

function bytesToBase64(bytes) {
  let binary = "";
  for (let index = 0; index < bytes.length; index += 1) {
    binary += String.fromCharCode(bytes[index]);
  }
  return btoa(binary);
}

function base64ToBytes(value) {
  const binary = atob(value);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

function bytesToHex(bytes) {
  return Array.from(bytes, (value) => value.toString(16).padStart(2, "0")).join("");
}

function hexToBytes(value) {
  const normalized = String(value || "");
  const bytes = new Uint8Array(normalized.length / 2);
  for (let index = 0; index < bytes.length; index += 1) {
    bytes[index] = Number.parseInt(normalized.slice(index * 2, index * 2 + 2), 16);
  }
  return bytes;
}

function constantTimeEqual(left, right) {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index += 1) {
    difference |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return difference === 0;
}

async function sha256Hex(value) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(String(value)),
  );
  return bytesToHex(new Uint8Array(digest));
}

async function derivePassword(password, saltBase64) {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(String(password)),
    "PBKDF2",
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: base64ToBytes(saltBase64),
      iterations: 100000,
    },
    key,
    256,
  );
  return bytesToBase64(new Uint8Array(bits));
}

async function makePassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const saltBase64 = bytesToBase64(salt);
  return `${saltBase64}:${await derivePassword(password, saltBase64)}`;
}

async function verifyPassword(password, stored) {
  if (/^[0-9a-f]{32}:[0-9a-f]{128}$/i.test(String(stored || ""))) {
    const [saltHex, expectedHex] = String(stored).split(":");
    try {
      const derived = await scryptAsync(String(password), hexToBytes(saltHex), {
        N: 16384,
        r: 8,
        p: 1,
        dkLen: 64,
      });
      return constantTimeEqual(bytesToHex(derived), expectedHex.toLowerCase());
    } catch {
      return false;
    }
  }
  const [salt, expected] = String(stored || "").split(":");
  if (!salt || !expected) return false;
  const actual = await derivePassword(password, salt);
  return constantTimeEqual(actual, expected);
}

async function getJson(env, key) {
  return env.LEDGER_KV.get(key, "json");
}

async function putJson(env, key, value, options = {}) {
  await env.LEDGER_KV.put(key, JSON.stringify(value), options);
}

async function listJson(env, prefix) {
  const keys = [];
  let cursor;
  do {
    const page = await env.LEDGER_KV.list({ prefix, cursor });
    keys.push(...page.keys);
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  const values = await Promise.all(keys.map((entry) => getJson(env, entry.name)));
  return values.filter(Boolean);
}

function publicUser(row) {
  return {
    id: Number(row.id),
    username: row.username,
    displayName: row.displayName,
    role: row.role,
    active: Boolean(row.active),
  };
}

async function ensureAdmin(env) {
  const existing = await getJson(env, "user:1");
  if (existing) return existing;
  const username = String(env.LEDGER_ADMIN_USER || "admin").trim();
  const password = String(env.LEDGER_ADMIN_PASSWORD || "Ledger-2026!");
  const user = {
    id: 1,
    username,
    displayName: String(env.LEDGER_ADMIN_NAME || "区域二大队四中队"),
    passwordHash: await makePassword(password),
    role: "admin",
    active: true,
    createdAt: Date.now(),
  };
  await putJson(env, "user:1", user);
  await env.LEDGER_KV.put(`username:${username}`, "1");
  return user;
}

async function currentSession(request, env) {
  const authorization = request.headers.get("authorization") || "";
  if (!authorization.startsWith("Bearer ")) return null;
  const token = authorization.slice(7).trim();
  if (!token) return null;
  const tokenHash = await sha256Hex(token);
  const session = await getJson(env, `session:${tokenHash}`);
  if (!session) return null;
  if (Number(session.expiresAt || 0) <= Date.now()) {
    await env.LEDGER_KV.delete(`session:${tokenHash}`);
    return null;
  }
  const user = await getJson(env, `user:${session.userId}`);
  if (!user || !user.active) return null;
  return { tokenHash, session, user };
}

async function requireUser(request, env, admin = false) {
  const current = await currentSession(request, env);
  if (!current) return { response: errorResponse(request, 401, "登录已失效，请重新登录") };
  if (admin && current.user.role !== "admin") {
    return { response: errorResponse(request, 403, "仅管理员可执行此操作") };
  }
  return current;
}

async function createTrainingBatch(request, env, { force, triggerSource }) {
  const rows = await listJson(env, "correction:");
  const available = rows
    .filter((row) => row.status === "approved" && !row.batchId)
    .sort((a, b) => Number(a.createdAt || 0) - Number(b.createdAt || 0));
  if (!available.length) {
    if (force) throw Object.assign(new Error("没有尚未进入批次的审核通过样本"), { status: 400 });
    return null;
  }
  const minimum = Number(env.LEDGER_TRAIN_BATCH_SIZE || 20);
  if (!force && available.length < minimum) return null;
  const batchId = `batch_${new Date().toISOString().replace(/[-:.TZ]/g, "").slice(0, 14)}_${crypto.randomUUID().slice(0, 4)}`;
  for (const row of available) {
    row.batchId = batchId;
    await putJson(env, `correction:${row.id}`, row);
  }
  const id = Date.now();
  const job = {
    id,
    batchId,
    status: "queued",
    sampleCount: available.length,
    batchPath: `kv://airport-ledger/corrections/${batchId}`,
    triggerSource,
    createdAt: Date.now(),
    startedAt: null,
    finishedAt: null,
    message: `云端批次已排队，共 ${available.length} 条审核通过样本`,
  };
  await putJson(env, `training:${id}`, job);
  return { batchId, sampleCount: available.length, path: job.batchPath };
}

function fridayUpstreamEndpoint(baseUrl) {
  const normalized = String(baseUrl || "").trim().replace(/\/+$/, "");
  if (!normalized) return "";
  return normalized.endsWith("/chat/completions")
    ? normalized
    : `${normalized}/chat/completions`;
}

async function handleFridayChat(request, env) {
  const body = await readJson(request, 32 * 1024);
  const message = String(body.message || "").trim().slice(0, 1200);
  const context = String(body.context || "").trim().slice(0, 1200);
  if (!message) return errorResponse(request, 400, "缺少语音指令文本");
  const endpoint = fridayUpstreamEndpoint(env.UPSTREAM_BASE_URL);
  const apiKey = String(env.UPSTREAM_API_KEY || "").trim();
  const model = String(env.UPSTREAM_MODEL || "").trim();
  if (!endpoint || !apiKey || !model) {
    return errorResponse(request, 503, "Friday 智能对话服务尚未配置");
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 12000);
  try {
    const upstream = await fetch(endpoint, {
      method: "POST",
      headers: {
        authorization: `Bearer ${apiKey}`,
        "content-type": "application/json; charset=utf-8",
        accept: "application/json",
      },
      body: JSON.stringify({
        model,
        temperature: 0.35,
        max_tokens: 220,
        enable_thinking: false,
        messages: [
          {
            role: "system",
            content:
              "你是工作人员的私人中文语音管家 Friday。称呼用户为 Boss，语气克制、简洁、可靠。不要主动索要登机牌、身份证件、航班或安检信息；只有用户明确询问安检业务时才使用安检术语。用户说参加年会、聚会或活动时，应给出时间、着装、交通或礼品等准备建议，不要反问排班或调休。只给一到两句可执行建议，最多追问一个关键信息。不得声称已执行尚未完成的写日历、发消息、建单或拍照操作。",
          },
          {
            role: "user",
            content: `${context ? `${context}\n` : ""}${message}`,
          },
        ],
      }),
      signal: controller.signal,
    });
    const upstreamText = await upstream.text();
    let upstreamJson = null;
    try {
      upstreamJson = JSON.parse(upstreamText);
    } catch {
      upstreamJson = null;
    }
    if (!upstream.ok || !upstreamJson) {
      return errorResponse(
        request,
        upstream.status || 502,
        upstreamJson?.error?.message || "Friday 智能对话暂时不可用",
      );
    }
    const content = upstreamJson?.choices?.[0]?.message?.content;
    const text = typeof content === "string"
      ? content.trim()
      : Array.isArray(content)
        ? content
            .map((item) => (typeof item?.text === "string" ? item.text : ""))
            .join("")
            .trim()
        : "";
    if (!text) return errorResponse(request, 502, "Friday 智能对话未返回内容");
    return jsonResponse(request, 200, { text });
  } catch {
    return errorResponse(request, 504, "Friday 智能对话响应超时");
  } finally {
    clearTimeout(timer);
  }
}

const FRIDAY_NEWS_FEEDS = {
  top: {
    url: "https://www.chinanews.com/rss/scroll-news.xml",
    source: "中国新闻网",
  },
  china: {
    url: "https://www.chinanews.com/rss/china.xml",
    source: "中国新闻网",
  },
  world: {
    url: "https://www.chinanews.com/rss/world.xml",
    source: "中国新闻网",
  },
  finance: {
    url: "https://www.chinanews.com/rss/finance.xml",
    source: "中国新闻网",
  },
  sports: {
    url: "https://www.chinanews.com/rss/sports.xml",
    source: "中国新闻网",
  },
  tech: {
    url: "https://rss.sina.com.cn/tech/rollnews.xml",
    source: "新浪科技",
  },
};

function decodeXmlText(value) {
  return String(value || "")
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&#x([0-9a-f]+);/gi, (_, hex) => {
      try {
        return String.fromCodePoint(Number.parseInt(hex, 16));
      } catch {
        return "";
      }
    })
    .replace(/&#(\d+);/g, (_, decimal) => {
      try {
        return String.fromCodePoint(Number.parseInt(decimal, 10));
      } catch {
        return "";
      }
    })
    .replace(/&nbsp;/gi, " ")
    .replace(/&quot;/gi, '"')
    .replace(/&apos;/gi, "'")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&amp;/gi, "&");
}

function rssTag(block, tagNames) {
  for (const tag of tagNames) {
    const match = block.match(
      new RegExp(`<${tag}(?:\\s[^>]*)?>([\\s\\S]*?)<\\/${tag}>`, "i"),
    );
    if (match) return decodeXmlText(match[1]).replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
  }
  return "";
}

async function handleFridayNews(request, url) {
  const requested = String(url.searchParams.get("category") || "top").toLowerCase();
  const category = Object.prototype.hasOwnProperty.call(FRIDAY_NEWS_FEEDS, requested)
    ? requested
    : "top";
  const limit = Math.max(1, Math.min(8, Number(url.searchParams.get("limit") || 5)));
  const feed = FRIDAY_NEWS_FEEDS[category];
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 9000);
  try {
    const response = await fetch(feed.url, {
      headers: {
        "user-agent": "Mozilla/5.0 AirportLedgerFriday/1.0",
        accept: "application/rss+xml, application/xml, text/xml",
      },
      signal: controller.signal,
    });
    if (!response.ok) {
      return errorResponse(request, response.status || 502, "新闻源暂时不可用");
    }
    const xml = await response.text();
    const itemBlocks = Array.from(
      xml.matchAll(/<item\b[^>]*>[\s\S]*?<\/item>/gi),
      (match) => match[0],
    );
    const entryBlocks = itemBlocks.length
      ? itemBlocks
      : Array.from(
          xml.matchAll(/<entry\b[^>]*>[\s\S]*?<\/entry>/gi),
          (match) => match[0],
        );
    const items = entryBlocks
      .map((block) => ({
        title: rssTag(block, ["title"]),
        link: rssTag(block, ["link", "guid"]),
        published: rssTag(block, ["pubDate", "published", "updated"]),
        summary: rssTag(block, ["description", "summary", "content"]).slice(0, 220),
        source: feed.source,
      }))
      .filter((item) => item.title)
      .slice(0, limit);
    return jsonResponse(request, 200, {
      category,
      source: feed.source,
      items,
    });
  } catch {
    return errorResponse(request, 504, "新闻源响应超时");
  } finally {
    clearTimeout(timer);
  }
}

async function handleFridayTts(request) {
  const body = await readJson(request, 32 * 1024);
  const text = String(body.text || "").trim().slice(0, 800);
  const style = String(body.style || "britishButler");
  const chinese = /[\u4e00-\u9fff]/u.test(text);
  if (!text) return errorResponse(request, 400, "缺少待播报文本");
  const profile = chinese
    ? style === "clearHeroine"
      ? { voice: "zh-CN-XiaoyiNeural", rate: "-4%", pitch: "+2Hz" }
      : style === "gentleHeroine"
        ? { voice: "zh-CN-XiaoxiaoNeural", rate: "-5%", pitch: "+1Hz" }
        : style === "calmOperations"
          ? { voice: "zh-CN-YunjianNeural", rate: "-10%", pitch: "-6Hz" }
          : style === "concise"
            ? { voice: "zh-CN-YunxiNeural", rate: "-6%", pitch: "-4Hz" }
            : { voice: "zh-CN-YunyangNeural", rate: "-8%", pitch: "-6Hz" }
    : style === "clearHeroine" || style === "gentleHeroine"
      ? { voice: "en-GB-SoniaNeural", rate: "-4%", pitch: "+0Hz" }
      : style === "calmOperations"
        ? { voice: "en-GB-RyanNeural", rate: "-8%", pitch: "-4Hz" }
        : style === "concise"
          ? { voice: "en-GB-RyanNeural", rate: "-3%", pitch: "-2Hz" }
          : { voice: "en-GB-RyanNeural", rate: "-7%", pitch: "-4Hz" };
  try {
    const audio = await synthesizeEdgeSpeech({
      text,
      voice: profile.voice,
      lang: chinese ? "zh-CN" : "en-GB",
      rate: profile.rate,
      pitch: profile.pitch,
      volume: "+0%",
      outputFormat: "audio-24khz-48kbitrate-mono-mp3",
      timeoutMs: 15000,
    });
    return jsonResponse(request, 200, {
      audioBase64: bytesToBase64(audio),
      mimeType: "audio/mpeg",
      voice: profile.voice,
      rate: profile.rate,
      pitch: profile.pitch,
    });
  } catch (error) {
    return errorResponse(
      request,
      502,
      `神经语音暂时不可用：${String(error?.message || error).slice(0, 120)}`,
    );
  }
}

async function handleApi(request, env, url) {
  await ensureAdmin(env);
  const method = request.method || "GET";
  const pathname = url.pathname;

  if (pathname === "/api/health" && method === "GET") {
    return jsonResponse(request, 200, {
      ok: true,
      version: "1.0.0-cloud",
      webVersion: "",
      time: Date.now(),
    });
  }
  if (pathname === "/api/friday/chat" && method === "POST") {
    return handleFridayChat(request, env);
  }
  if (pathname === "/api/friday/news" && method === "GET") {
    return handleFridayNews(request, url);
  }
  if (pathname === "/api/friday/tts" && method === "POST") {
    return handleFridayTts(request);
  }

  if (pathname === "/api/login" && method === "POST") {
    const body = await readJson(request);
    const username = String(body.username || "").trim();
    const userId = await env.LEDGER_KV.get(`username:${username}`);
    const user = userId ? await getJson(env, `user:${userId}`) : null;
    if (!user || !user.active || !(await verifyPassword(String(body.password || ""), user.passwordHash))) {
      return errorResponse(request, 401, "账号或密码错误");
    }
    const token = bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
    const now = Date.now();
    await putJson(
      env,
      `session:${await sha256Hex(token)}`,
      { userId: Number(user.id), createdAt: now, expiresAt: now + SESSION_SECONDS * 1000 },
      { expirationTtl: SESSION_SECONDS },
    );
    return jsonResponse(request, 200, { token, user: publicUser(user) });
  }

  if (pathname === "/api/logout" && method === "POST") {
    const current = await currentSession(request, env);
    if (current) await env.LEDGER_KV.delete(`session:${current.tokenHash}`);
    return new Response(null, { status: 204, headers: corsHeaders(request) });
  }

  if (pathname === "/api/admin/users") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    if (method === "GET") {
      const users = await listJson(env, "user:");
      users.sort((a, b) => (a.role === b.role ? a.id - b.id : a.role === "admin" ? -1 : 1));
      return jsonResponse(request, 200, users.map(publicUser));
    }
    if (method === "POST") {
      const body = await readJson(request);
      const username = String(body.username || "").trim();
      const password = String(body.password || "");
      const displayName = String(body.displayName || "").trim() || username;
      if (!/^[a-zA-Z0-9_.-]{3,32}$/.test(username)) {
        return errorResponse(request, 400, "账号需为 3–32 位字母、数字、点或下划线");
      }
      if (password.length < 6) return errorResponse(request, 400, "密码至少 6 位");
      if (await env.LEDGER_KV.get(`username:${username}`)) {
        return errorResponse(request, 409, "账号已存在");
      }
      const id = Math.max(Date.now(), 2);
      const user = {
        id,
        username,
        displayName,
        passwordHash: await makePassword(password),
        role: "staff",
        active: true,
        createdAt: Date.now(),
      };
      await putJson(env, `user:${id}`, user);
      await env.LEDGER_KV.put(`username:${username}`, String(id));
      return jsonResponse(request, 201, publicUser(user));
    }
  }

  const userMatch = pathname.match(/^\/api\/admin\/users\/(\d+)$/);
  if (userMatch) {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const id = Number(userMatch[1]);
    const existing = await getJson(env, `user:${id}`);
    if (!existing) return errorResponse(request, 404, "账号不存在");
    if (method === "PATCH") {
      const body = await readJson(request);
      const active = body.active == null ? existing.active : Boolean(body.active);
      if (id === current.user.id && !active) {
        return errorResponse(request, 400, "不能停用当前管理员账号");
      }
      existing.displayName = body.displayName == null
        ? existing.displayName
        : String(body.displayName).trim() || existing.username;
      existing.active = active;
      if (body.password != null) existing.passwordHash = await makePassword(String(body.password));
      await putJson(env, `user:${id}`, existing);
      return jsonResponse(request, 200, publicUser(existing));
    }
    if (method === "DELETE") {
      if (id === current.user.id) return errorResponse(request, 400, "不能删除当前管理员账号");
      const tasks = await listJson(env, "task:");
      if (tasks.some((task) => Number(task.ownerId) === id)) {
        existing.active = false;
        await putJson(env, `user:${id}`, existing);
        return jsonResponse(request, 200, { disabled: true });
      }
      await env.LEDGER_KV.delete(`user:${id}`);
      await env.LEDGER_KV.delete(`username:${existing.username}`);
      return new Response(null, { status: 204, headers: corsHeaders(request) });
    }
  }

  if (pathname === "/api/tasks" && method === "GET") {
    const current = await requireUser(request, env);
    if (current.response) return current.response;
    const tasks = await listJson(env, "task:");
    const visible = current.user.role === "admin"
      ? tasks
      : tasks.filter((task) => Number(task.ownerId) === Number(current.user.id));
    visible.sort((a, b) => {
      const dateA = Number(a.notifyTime || a.createdAt || 0);
      const dateB = Number(b.notifyTime || b.createdAt || 0);
      if (dateB !== dateA) return dateB - dateA;
      return Number(b.updatedAt || 0) - Number(a.updatedAt || 0);
    });
    return jsonResponse(request, 200, visible);
  }

  const taskMatch = pathname.match(/^\/api\/tasks\/([^/]+)$/);
  if (taskMatch && method === "PUT") {
    const current = await requireUser(request, env);
    if (current.response) return current.response;
    const taskId = decodeURIComponent(taskMatch[1]);
    const body = await readJson(request);
    if (!body.task || body.task.id !== taskId) {
      return errorResponse(request, 400, "任务数据与编号不一致");
    }
    const existing = await getJson(env, `task:${taskId}`);
    if (existing && Number(existing.ownerId) !== Number(current.user.id) && current.user.role !== "admin") {
      return errorResponse(request, 403, "不能修改其他账号的任务");
    }
    const ownerId = existing ? Number(existing.ownerId) : Number(current.user.id);
    const owner = await getJson(env, `user:${ownerId}`);
    const receivedAt = existing?.receivedAt || Date.now();
    const task = {
      ...body.task,
      ownerId,
      ownerName: owner?.displayName || owner?.username || "",
      submitted: Boolean(body.task.leaveTime),
      serverReceivedAt: receivedAt,
      updatedAt: body.task.updatedAt || Date.now(),
    };
    await putJson(env, `task:${taskId}`, task);
    for (const photo of Array.isArray(body.photos) ? body.photos : []) {
      if (!photo?.id || !photo?.dataUrl) continue;
      await putJson(env, `photo:${photo.id}`, {
        id: photo.id,
        taskId,
        kind: photo.kind || "sign",
        dataUrl: photo.dataUrl,
        createdAt: Date.now(),
      });
    }
    return jsonResponse(request, 200, { id: taskId, receivedAt });
  }

  if (pathname === "/api/corrections" && method === "POST") {
    const current = await requireUser(request, env);
    if (current.response) return current.response;
    const body = await readJson(request);
    if (!body.id || !body.original || !body.corrected) {
      return errorResponse(request, 400, "纠错样本不完整");
    }
    const record = {
      id: String(body.id),
      taskId: String(body.taskId || ""),
      photoId: String(body.photoId || ""),
      operatorId: Number(current.user.id),
      operatorName: current.user.displayName || current.user.username,
      original: body.original,
      corrected: body.corrected,
      changedFields: Array.isArray(body.changedFields) ? body.changedFields : [],
      status: "pending",
      hasPhoto: Boolean(body.photoDataUrl),
      createdAt: Number(body.createdAt || Date.now()),
    };
    await putJson(env, `correction:${record.id}`, record);
    if (body.photoDataUrl) {
      await putJson(env, `correction-photo:${record.id}`, {
        dataUrl: body.photoDataUrl,
        createdAt: Date.now(),
      });
    }
    return jsonResponse(request, 201, { id: record.id });
  }

  if (pathname === "/api/admin/corrections" && method === "GET") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const rows = await listJson(env, "correction:");
    rows.sort((a, b) => Number(b.createdAt || 0) - Number(a.createdAt || 0));
    return jsonResponse(request, 200, rows.map((row) => ({
      ...row,
      uploaded: true,
      photoUrl: row.hasPhoto
        ? `/api/photos/corrections/${encodeURIComponent(row.id)}`
        : undefined,
    })));
  }

  const correctionMatch = pathname.match(/^\/api\/admin\/corrections\/([^/]+)$/);
  if (correctionMatch && method === "PATCH") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const body = await readJson(request);
    if (!["approved", "rejected", "pending"].includes(body.status)) {
      return errorResponse(request, 400, "状态不正确");
    }
    const id = decodeURIComponent(correctionMatch[1]);
    const record = await getJson(env, `correction:${id}`);
    if (!record) return errorResponse(request, 404, "纠错样本不存在");
    record.status = body.status;
    record.reviewedAt = Date.now();
    record.reviewedBy = Number(current.user.id);
    await putJson(env, `correction:${id}`, record);
    if (body.status === "approved") {
      await createTrainingBatch(request, env, { force: false, triggerSource: "automatic_review" });
    }
    return new Response(null, { status: 204, headers: corsHeaders(request) });
  }

  if (pathname === "/api/admin/training-batches" && method === "POST") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const batch = await createTrainingBatch(request, env, { force: true, triggerSource: "admin_manual" });
    return jsonResponse(request, 201, batch);
  }

  if (pathname === "/api/admin/training-jobs" && method === "GET") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const jobs = await listJson(env, "training:");
    jobs.sort((a, b) => Number(b.id) - Number(a.id));
    return jsonResponse(request, 200, jobs);
  }

  if (pathname === "/api/ocr-benchmarks" && method === "POST") {
    const current = await requireUser(request, env);
    if (current.response) return current.response;
    const body = await readJson(request);
    const id = Date.now();
    const record = {
      id,
      operatorName: current.user.displayName || current.user.username,
      deviceLabel: String(body.deviceLabel || "未知设备"),
      userAgent: String(body.userAgent || ""),
      durationMs: Math.max(0, Math.round(Number(body.durationMs || 0))),
      regionCount: Math.max(0, Math.round(Number(body.regionCount || 0))),
      heapBefore: body.heapBefore == null ? null : Number(body.heapBefore),
      heapAfter: body.heapAfter == null ? null : Number(body.heapAfter),
      createdAt: Date.now(),
    };
    await putJson(env, `benchmark:${id}`, record);
    return jsonResponse(request, 201, { saved: true });
  }

  if (pathname === "/api/admin/ocr-benchmarks" && method === "GET") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const rows = await listJson(env, "benchmark:");
    rows.sort((a, b) => Number(b.id) - Number(a.id));
    return jsonResponse(request, 200, rows.slice(0, 50));
  }

  const correctionPhotoMatch = pathname.match(/^\/api\/photos\/corrections\/([^/]+)$/);
  if (correctionPhotoMatch && method === "GET") {
    const current = await requireUser(request, env, true);
    if (current.response) return current.response;
    const id = decodeURIComponent(correctionPhotoMatch[1]);
    const stored = await getJson(env, `correction-photo:${id}`);
    if (!stored?.dataUrl) return errorResponse(request, 404, "照片不存在");
    const match = stored.dataUrl.match(/^data:(image\/(?:jpeg|jpg|png|webp));base64,(.+)$/);
    if (!match) return errorResponse(request, 404, "照片格式不正确");
    return new Response(base64ToBytes(match[2]), {
      status: 200,
      headers: {
        "content-type": match[1],
        "cache-control": "private, max-age=3600",
        ...corsHeaders(request),
      },
    });
  }

  return errorResponse(request, 404, "接口不存在");
}

export default {
  async fetch(request, env, context) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/api/")) {
      if (request.method === "OPTIONS") {
        return new Response(null, { status: 204, headers: corsHeaders(request) });
      }
      try {
        return await handleApi(request, env, url);
      } catch (error) {
        return errorResponse(
          request,
          Number(error?.status || 500),
          String(error?.message || "服务器内部错误"),
        );
      }
    }
    return ocrWorker.fetch(request, env, context);
  },
};
