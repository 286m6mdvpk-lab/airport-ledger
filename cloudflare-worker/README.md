# Airport OCR Proxy

Cloudflare Worker for the Flutter Web shared vision OCR flow. The browser sends
an OpenAI-compatible `POST /` or `POST /chat/completions` request without a
ModelScope key. The Worker adds the upstream key and forces the configured
vision model. Image base64 is only forwarded in memory and is never logged.
The Worker first requests a fast, non-thinking result, then retries once with
thinking enabled only when the fast result is malformed or missing fields. The
whole upstream budget stays below the browser's 30 second timeout.

## Files

- `worker.js`: CORS, request validation, upstream forwarding, unified JSON errors.
- `wrangler.toml`: Worker name `airport-ocr-proxy`.
- `package.json`: pinned Wrangler dependency and deploy scripts.

## Secrets

Secrets are never stored in this directory or committed to Git.

```powershell
cd D:\ppt\airport_ledger\cloudflare-worker
npm install
npx wrangler secret put UPSTREAM_BASE_URL
npx wrangler secret put UPSTREAM_API_KEY
npx wrangler secret put UPSTREAM_MODEL
```

Optional access gate:

```powershell
npx wrangler secret put APP_SHARED_TOKEN
```

If `APP_SHARED_TOKEN` is configured, clients must send either
`X-App-Token: <token>` or `Authorization: Bearer <token>`. A static public web
page cannot keep that value secret, so it is disabled by default.

## Deploy

Wrangler reads `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` from the local
environment. The token needs permission to edit Workers scripts for this
account.

```powershell
npm run deploy
```

Target URL:

```text
https://airport-ocr-proxy.bgch96jjz2.workers.dev
```

## Test

Health check:

```powershell
Invoke-RestMethod https://airport-ocr-proxy.bgch96jjz2.workers.dev/health
```

OpenAI-compatible request:

```powershell
$body = @{
  messages = @(
    @{ role = "system"; content = "只输出 JSON" },
    @{ role = "user"; content = "测试" }
  )
} | ConvertTo-Json -Depth 8
Invoke-RestMethod -Method Post `
  -Uri https://airport-ocr-proxy.bgch96jjz2.workers.dev/ `
  -ContentType "application/json" `
  -Body $body
```

All errors return JSON in the form:

```json
{ "error": "human-readable message", "code": "stable_error_code" }
```
