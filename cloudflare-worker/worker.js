const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};

const REQUIRED_VISION_FIELDS = [
  "airline",
  "flightDate",
  "flightNo",
  "aircraftNo",
  "gate",
  "baggageCount",
  "staffCount",
  "securityStaff",
  "groundStaff",
  "carrierRep",
  "remark",
];

// The browser keeps a 30 second timeout. Leave a small response margin so the
// Worker can return a structured error before the browser cancels the request.
const TOTAL_UPSTREAM_BUDGET_MS = 29000;
const FAST_ATTEMPT_TIMEOUT_MS = 10000;
const RETRY_TIMEOUT_CAP_MS = 20000;

function corsHeaders(request) {
  return {
    "access-control-allow-origin": request.headers.get("origin") || "*",
    "access-control-allow-methods": "GET,POST,OPTIONS",
    "access-control-allow-headers": "Content-Type,Authorization,X-App-Token",
    "access-control-max-age": "86400",
    vary: "Origin",
  };
}

function jsonResponse(request, status, value) {
  return new Response(JSON.stringify(value), {
    status,
    headers: {
      ...JSON_HEADERS,
      ...corsHeaders(request),
    },
  });
}

function errorResponse(request, status, code, message) {
  return jsonResponse(request, status, {
    error: message,
    code,
  });
}

function upstreamEndpoint(baseUrl) {
  const normalized = String(baseUrl || "").trim().replace(/\/+$/, "");
  if (!normalized) {
    return "";
  }
  return normalized.endsWith("/chat/completions")
    ? normalized
    : `${normalized}/chat/completions`;
}

function authorized(request, env) {
  const expected = String(env.APP_SHARED_TOKEN || "").trim();
  if (!expected) {
    return true;
  }
  const appToken = String(request.headers.get("x-app-token") || "").trim();
  if (appToken === expected) {
    return true;
  }
  const authorization = String(request.headers.get("authorization") || "").trim();
  return authorization === `Bearer ${expected}`;
}

function messageContent(responseJson) {
  const message = responseJson?.choices?.[0]?.message;
  const content = message?.content;
  if (typeof content === "string") {
    return content;
  }
  if (Array.isArray(content)) {
    return content
      .map((item) => (typeof item?.text === "string" ? item.text : ""))
      .join("");
  }
  return "";
}

function parseVisionContent(content) {
  let normalized = String(content || "").trim();
  if (!normalized) {
    return null;
  }
  normalized = normalized
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/, "");
  try {
    const parsed = JSON.parse(normalized);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? parsed
      : null;
  } catch {
    const start = normalized.indexOf("{");
    const end = normalized.lastIndexOf("}");
    if (start < 0 || end <= start) {
      return null;
    }
    try {
      const parsed = JSON.parse(normalized.slice(start, end + 1));
      return parsed && typeof parsed === "object" && !Array.isArray(parsed)
        ? parsed
        : null;
    } catch {
      return null;
    }
  }
}

function hasCompleteVisionFields(responseJson) {
  const fields = parseVisionContent(messageContent(responseJson));
  return Boolean(
    fields &&
      REQUIRED_VISION_FIELDS.every((field) =>
        Object.prototype.hasOwnProperty.call(fields, field),
      ),
  );
}

async function requestUpstream({
  endpoint,
  apiKey,
  body,
  model,
  enableThinking,
  timeoutMs,
}) {
  const payload = {
    ...body,
    model,
    stream: false,
    enable_thinking: enableThinking,
  };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetch(endpoint, {
      method: "POST",
      headers: {
        authorization: `Bearer ${apiKey}`,
        "content-type": "application/json; charset=utf-8",
        accept: "application/json",
      },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    const responseText = await response.text();
    let responseJson;
    try {
      responseJson = JSON.parse(responseText);
    } catch {
      responseJson = null;
    }
    return {
      ok: response.ok,
      status: response.status,
      responseJson,
      responseText,
      timedOut: false,
      transportError: false,
    };
  } catch (error) {
    const timedOut =
      error?.name === "TimeoutError" || error?.name === "AbortError";
    return {
      ok: false,
      status: timedOut ? 504 : 502,
      responseJson: null,
      responseText: "",
      timedOut,
      transportError: true,
    };
  } finally {
    clearTimeout(timer);
  }
}

function upstreamFailureResponse(request, attempt) {
  const upstreamMessage =
    attempt.responseJson?.error?.message ||
    attempt.responseJson?.message ||
    `上游视觉模型请求失败（HTTP ${attempt.status}）`;
  return jsonResponse(request, attempt.status, {
    error: String(upstreamMessage),
    code: attempt.transportError
      ? attempt.timedOut
        ? "upstream_timeout"
        : "upstream_unreachable"
      : "upstream_error",
    upstreamStatus: attempt.status,
  });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: corsHeaders(request),
      });
    }

    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse(request, 200, {
        ok: true,
        service: "airport-ocr-proxy",
        model: String(env.UPSTREAM_MODEL || ""),
        upstreamConfigured: Boolean(
          env.UPSTREAM_BASE_URL &&
            env.UPSTREAM_API_KEY &&
            env.UPSTREAM_MODEL,
        ),
      });
    }

    if (
      request.method !== "POST" ||
      (url.pathname !== "/" && url.pathname !== "/chat/completions")
    ) {
      return errorResponse(
        request,
        405,
        "method_not_allowed",
        "仅支持 POST / 或 POST /chat/completions",
      );
    }

    if (!authorized(request, env)) {
      return errorResponse(
        request,
        401,
        "app_token_invalid",
        "共享识别访问令牌无效",
      );
    }

    const endpoint = upstreamEndpoint(env.UPSTREAM_BASE_URL);
    const apiKey = String(env.UPSTREAM_API_KEY || "").trim();
    const model = String(env.UPSTREAM_MODEL || "").trim();
    if (!endpoint || !apiKey || !model) {
      return errorResponse(
        request,
        500,
        "worker_not_configured",
        "Worker 尚未完成 UPSTREAM_BASE_URL、UPSTREAM_API_KEY、UPSTREAM_MODEL 配置",
      );
    }

    const contentLength = Number(request.headers.get("content-length") || "0");
    if (Number.isFinite(contentLength) && contentLength > 14 * 1024 * 1024) {
      return errorResponse(
        request,
        413,
        "payload_too_large",
        "请求体超过 14MB",
      );
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return errorResponse(
        request,
        400,
        "invalid_json",
        "请求体不是有效 JSON",
      );
    }

    if (!body || typeof body !== "object" || !Array.isArray(body.messages)) {
      return errorResponse(
        request,
        400,
        "messages_required",
        "请求体必须包含 messages 数组",
      );
    }

    // Never log, persist, or return image base64. The Worker only forwards the
    // request in memory and forces the server-side model.
    const startedAt = Date.now();
    const remainingBudget = () =>
      Math.max(
        0,
        TOTAL_UPSTREAM_BUDGET_MS - (Date.now() - startedAt) - 500,
      );

    // Fast path: disable hidden thinking so normal requests return in a few
    // seconds. If the model returns malformed or incomplete JSON, retry once
    // with thinking enabled while staying inside the web client's timeout.
    const fastAttempt = await requestUpstream({
      endpoint,
      apiKey,
      body,
      model,
      enableThinking: false,
      timeoutMs: Math.min(FAST_ATTEMPT_TIMEOUT_MS, remainingBudget()),
    });

    if (fastAttempt.ok && hasCompleteVisionFields(fastAttempt.responseJson)) {
      return jsonResponse(request, fastAttempt.status, fastAttempt.responseJson);
    }

    // Authentication and request-shape errors will not improve on retry.
    if (
      !fastAttempt.transportError &&
      [400, 401, 403, 404].includes(fastAttempt.status)
    ) {
      return upstreamFailureResponse(request, fastAttempt);
    }

    const retryBudget = Math.min(
      RETRY_TIMEOUT_CAP_MS,
      remainingBudget(),
    );
    if (retryBudget >= 1000) {
      const accurateAttempt = await requestUpstream({
        endpoint,
        apiKey,
        body,
        model,
        enableThinking: true,
        timeoutMs: retryBudget,
      });
      if (
        accurateAttempt.ok &&
        hasCompleteVisionFields(accurateAttempt.responseJson)
      ) {
        return jsonResponse(
          request,
          accurateAttempt.status,
          accurateAttempt.responseJson,
        );
      }
      // Preserve a syntactically valid first result even if the retry failed;
      // the Flutter form remains editable and timeout/failure still degrades
      // without blocking the ledger workflow.
      if (fastAttempt.ok && fastAttempt.responseJson) {
        return jsonResponse(
          request,
          fastAttempt.status,
          fastAttempt.responseJson,
        );
      }
      if (!accurateAttempt.ok) {
        return upstreamFailureResponse(request, accurateAttempt);
      }
      return errorResponse(
        request,
        502,
        "vision_json_incomplete",
        "上游视觉模型返回的字段不完整",
      );
    }

    if (fastAttempt.ok && fastAttempt.responseJson) {
      return jsonResponse(request, fastAttempt.status, fastAttempt.responseJson);
    }
    if (fastAttempt.transportError) {
      return errorResponse(
        request,
        fastAttempt.status,
        fastAttempt.timedOut ? "upstream_timeout" : "upstream_unreachable",
        fastAttempt.timedOut
          ? "上游视觉模型响应超时"
          : "无法连接上游视觉模型服务",
      );
    }
    return upstreamFailureResponse(request, fastAttempt);
  },
};
