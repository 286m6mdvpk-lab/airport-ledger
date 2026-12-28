const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};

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
    const upstreamPayload = {
      ...body,
      model,
      stream: false,
    };

    let upstreamResponse;
    try {
      upstreamResponse = await fetch(endpoint, {
        method: "POST",
        headers: {
          authorization: `Bearer ${apiKey}`,
          "content-type": "application/json; charset=utf-8",
          accept: "application/json",
        },
        body: JSON.stringify(upstreamPayload),
        signal: AbortSignal.timeout(20000),
      });
    } catch (error) {
      const timedOut =
        error?.name === "TimeoutError" || error?.name === "AbortError";
      return errorResponse(
        request,
        timedOut ? 504 : 502,
        timedOut ? "upstream_timeout" : "upstream_unreachable",
        timedOut ? "上游视觉模型响应超时" : "无法连接上游视觉模型服务",
      );
    }

    const responseText = await upstreamResponse.text();
    let responseJson;
    try {
      responseJson = JSON.parse(responseText);
    } catch {
      return errorResponse(
        request,
        upstreamResponse.ok ? 502 : upstreamResponse.status,
        "upstream_invalid_json",
        upstreamResponse.ok
          ? "上游视觉模型返回了非 JSON 响应"
          : `上游视觉模型请求失败（HTTP ${upstreamResponse.status}）`,
      );
    }

    if (!upstreamResponse.ok) {
      const upstreamMessage =
        responseJson?.error?.message ||
        responseJson?.message ||
        `上游视觉模型请求失败（HTTP ${upstreamResponse.status}）`;
      return jsonResponse(request, upstreamResponse.status, {
        error: String(upstreamMessage),
        code: "upstream_error",
        upstreamStatus: upstreamResponse.status,
      });
    }

    return jsonResponse(request, upstreamResponse.status, responseJson);
  },
};
