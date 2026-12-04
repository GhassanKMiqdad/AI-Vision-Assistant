# API Specification — v1

> Status: **Contract v1** (authoritative). The FastAPI service implements this contract. The generated OpenAPI document is exported to `packages/shared-contracts/openapi.json`; the web app derives its TypeScript types from it and the Flutter app mirrors it in `apps/mobile/lib/data/models/`. If this document and the running service ever disagree, the service's `/api/v1/openapi.json` is the bug report and this document is the intent — fix one of them in the same change.

- Base path: `/api/v1`
- Format: JSON (UTF-8) except uploads (`multipart/form-data`) and binary image content.
- Times: ISO-8601 UTC strings (`2026-11-28T09:30:00Z`).
- IDs: UUIDv4 strings.
- Languages: `"ar"` | `"en"` (BCP-47 primary subtag). Default `ar`.
- Pagination: cursor-based — `?limit=20&cursor=<opaque>` → `{ "items": [...], "next_cursor": "..." | null }`.

## 1. Authentication

Two transports for the same token, chosen by client type:

| Client | Transport |
|---|---|
| Mobile (Flutter) | `Authorization: Bearer <access_token>`; refresh token stored in platform secure storage |
| Web (Next.js, same-origin via rewrite proxy) | `httpOnly`, `Secure`, `SameSite=Lax` cookies `ava_access` / `ava_refresh`. State-changing requests authenticated by cookie **must** send header `X-AVA-CSRF: 1` (CSRF mitigation; cross-site forms cannot set custom headers). |

- Access token: JWT (HS256), 15 min, claims `sub` (user id), `exp`, `iat`, `typ:"access"`, `jti`.
- Refresh token: opaque random 256-bit, stored **hashed** (SHA-256) server-side, 30 days, **rotated on every use**; reuse of a rotated token revokes the whole family.
- Passwords: Argon2id. Min length 10, max 128.

### Endpoints

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/auth/register` | `RegisterRequest` | `201 AuthResponse` (+ cookies when `X-AVA-Client: web`) |
| POST | `/auth/login` | `LoginRequest` | `200 AuthResponse` (+ cookies for web) |
| POST | `/auth/refresh` | `RefreshRequest` (mobile) or cookie (web) | `200 AuthResponse` |
| POST | `/auth/logout` | `RefreshRequest` or cookie | `204` (revokes refresh token, clears cookies) |
| GET | `/me` | — | `200 User` |
| PATCH | `/me` | `UpdateUserRequest` | `200 User` |
| DELETE | `/me` | — | `204` — deletes the account and **all** owned data and files |

```ts
RegisterRequest { email: string; password: string; display_name?: string; locale?: "ar" | "en" }
LoginRequest    { email: string; password: string }
RefreshRequest  { refresh_token: string }
AuthResponse    { user: User; access_token: string; refresh_token: string | null; token_type: "bearer"; expires_in: number }
                // web clients receive refresh_token: null (it lives only in the httpOnly cookie)
User            { id: string; email: string; display_name: string | null; locale: "ar" | "en"; created_at: string }
UpdateUserRequest { display_name?: string | null; locale?: "ar" | "en" }
```

Header `X-AVA-Client: web | mobile` tells the API which transport to use in responses.

## 2. System

| Method | Path | Response |
|---|---|---|
| GET | `/health` | `200 Health` — no auth |
| GET | `/capabilities` | `200 Capabilities` — no auth; what the configured AI stack can actually do |

```ts
Health { status: "ok"; version: string; database: "ok" | "unavailable" }

Capabilities {
  vision:   ProviderStatus;   // vision-language model (describe + conversation)
  ocr:      ProviderStatus;   // text extraction
  detection: ProviderStatus;  // object localisation (future; usually "unavailable")
  limits: { max_upload_bytes: number; accepted_mime_types: string[]; max_pdf_pages: number; max_question_chars: number }
}
ProviderStatus {
  provider: string;            // e.g. "tesseract", "ollama", "openai_compatible", "basic", "none"
  model: string | null;        // e.g. "qwen2.5vl:7b", "tesseract 5.3 ara+eng"
  mode: "live" | "basic" | "demo" | "unavailable";
  languages: ("ar" | "en")[];
  note: string | null;         // human-readable limitation, shown in UI
}
```

**Modes — honesty contract** (applies everywhere a `mode` appears):

| mode | Meaning | UI obligation |
|---|---|---|
| `live` | A real model processed the input | Show provider/model provenance |
| `basic` | No AI model; deterministic measurements only (dimensions, colours, brightness, OCR presence) | Show **BASIC** stamp + note "No vision model configured" |
| `demo` | Fixed illustrative data, never derived from the input | Show **DEMO** stamp; never mixed with real results. Only enabled when `AVA_DEMO_MODE=true` |
| `unavailable` | Capability not configured | Disable the feature with an explanation |

## 3. Sessions (the core resource)

A **Session** is one image (or document) plus everything derived from it: analyses and the conversation. History = the list of sessions.

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/sessions` | multipart: `file` (required), `title?`, `language?` | `201 SessionDetail` |
| GET | `/sessions` | query: `q?`, `pinned?`, `tag?`, `limit?` (1–50, default 20), `cursor?` | `200 Page<SessionSummary>` |
| GET | `/sessions/{id}` | — | `200 SessionDetail` |
| PATCH | `/sessions/{id}` | `UpdateSessionRequest` | `200 SessionSummary` |
| DELETE | `/sessions/{id}` | — | `204` — deletes session, analyses, messages, stored files |
| GET | `/sessions/{id}/image` | query: `variant=preview\|original` (default preview) | `200` image bytes, `Cache-Control: private, max-age=300` |
| POST | `/sessions/{id}/analyses` | `CreateAnalysisRequest` | `201 Analysis` (processing is synchronous in v1; `status` is final) |
| POST | `/sessions/{id}/messages` | `CreateMessageRequest` | `201 MessageExchange` |
| GET | `/sessions/{id}/export` | query: `format=txt\|md\|json`, `analysis_id?` | `200` file download (`Content-Disposition: attachment`) |

```ts
UpdateSessionRequest { title?: string; pinned?: boolean; tags?: string[] }   // tags: ≤10, each ≤32 chars

SessionSummary {
  id: string; title: string; pinned: boolean; tags: string[];
  source_kind: "image" | "pdf";
  preview_url: string;                 // relative: /api/v1/sessions/{id}/image
  snippet: string | null;              // first line of latest summary or extracted text
  analysis_count: number; message_count: number;
  created_at: string; updated_at: string;
}

SessionDetail extends SessionSummary {
  image: ImageAsset;
  analyses: Analysis[];                // oldest → newest
  messages: Message[];                 // oldest → newest
}

ImageAsset {
  mime_type: string;                   // stored preview mime (image/jpeg|png|webp)
  original_mime_type: string;          // e.g. application/pdf
  width: number; height: number; size_bytes: number;
  page_count: number | null;           // PDFs only
  sha256: string;
  exif_stripped: boolean;              // always true for stored derivatives
}

CreateAnalysisRequest { kind: "describe" | "ocr" | "document"; language?: "ar" | "en" }

Analysis {
  id: string; session_id: string; kind: "describe" | "ocr" | "document";
  status: "completed" | "failed";      // "pending"/"processing" reserved for async v2
  language: "ar" | "en";
  provider: ProviderRef;
  result: AnalysisResult | null;       // null iff status == "failed"
  error: ErrorBody | null;
  created_at: string; completed_at: string | null; duration_ms: number | null;
}
ProviderRef { provider: string; model: string | null; mode: "live" | "basic" | "demo" }

AnalysisResult {
  summary: string | null;              // the "reading"; null when nothing could be said honestly
  objects: DetectedObject[];           // may be empty
  text_blocks: TextBlock[];            // OCR output, reading order
  full_text: string | null;            // concatenated text, reading order
  document: DocumentStructure | null;  // kind == "document"
  tags: string[];
  measurements: ImageMeasurements;     // always present — deterministic, real
  quality: QualityReport;
  warnings: string[];                  // human-readable limitations, localised
}
DetectedObject { label: string; confidence: number | null; box: Box | null; source: "vlm" | "detector" }
TextBlock      { text: string; confidence: number | null; box: Box | null; language: "ar" | "en" | "mixed" | null; line_index: number }
Box            { x: number; y: number; w: number; h: number }   // normalised 0..1, origin top-left of the preview image
DocumentStructure {
  doc_type: string | null;             // e.g. "receipt", "id_card", "letter", "unknown"
  fields: { key: string; value: string; kind: "date" | "amount" | "email" | "phone" | "url" | "number" | "text"; confidence: number | null }[];
  pages: number;
}
ImageMeasurements {
  width: number; height: number; aspect_ratio: number;
  mean_brightness: number;             // 0..1
  contrast: number;                    // 0..1 (normalised RMS contrast)
  sharpness: number | null;            // variance-of-Laplacian, normalised 0..1
  dominant_colors: { hex: string; ratio: number }[];  // ≤5
  orientation: "landscape" | "portrait" | "square";
}
QualityReport {
  ocr_mean_confidence: number | null;  // 0..1
  low_light: boolean; blurry: boolean; low_resolution: boolean;
  notes: string[];
}

CreateMessageRequest { content: string; language?: "ar" | "en" }   // 1..2000 chars
MessageExchange { user_message: Message; assistant_message: Message }
Message {
  id: string; session_id: string; role: "user" | "assistant";
  content: string;
  provider: ProviderRef | null;        // assistant only
  status: "completed" | "failed";
  error: ErrorBody | null;
  created_at: string;
}
```

### Conversation rules

- The assistant always receives: the session image (preview variant), the most recent completed analysis summary + extracted text, and the last 12 messages.
- If `vision.mode` is not `live`, the assistant **does not pretend to see**. It answers with `mode: "basic"` and states plainly that no vision model is configured; it may still answer questions about **extracted text** and **measurements** by quoting them.
- A failed model call stores the user message and an assistant message with `status: "failed"` and an `error` — the user's question is never lost.

## 4. Errors

Every non-2xx response has this body:

```ts
ErrorResponse { error: ErrorBody }
ErrorBody { code: ErrorCode; message: string; details?: Record<string, unknown> | null; request_id: string | null }
```

| HTTP | `code` | When |
|---|---|---|
| 400 | `bad_request` | Malformed request |
| 401 | `unauthorized` | Missing/invalid/expired token |
| 403 | `forbidden` | CSRF header missing; not owner (we return 404 for other users' resources to avoid enumeration) |
| 404 | `not_found` | Resource missing or not owned |
| 409 | `conflict` | E-mail already registered |
| 413 | `file_too_large` | Upload > `max_upload_bytes` |
| 415 | `unsupported_media_type` | Magic bytes not in accepted list |
| 422 | `validation_error` | Schema validation (details: `[{loc, msg}]`); also `invalid_image` for undecodable / bomb images |
| 422 | `invalid_image` | Decodable check failed, too many pixels, too many PDF pages |
| 429 | `rate_limited` | Rate limit hit; `Retry-After` header set |
| 502 | `provider_error` | AI provider returned an error / malformed output |
| 503 | `provider_unavailable` | Capability not configured or provider unreachable |
| 504 | `provider_timeout` | AI provider exceeded timeout |
| 500 | `internal_error` | Unexpected (message is generic; details only in server logs) |

Every response carries `X-Request-ID`.

## 5. Limits (defaults, configurable by env)

| Setting | Default |
|---|---|
| `AVA_MAX_UPLOAD_BYTES` | 15 MiB |
| Accepted types | `image/jpeg`, `image/png`, `image/webp`, `application/pdf` |
| Max image pixels | 50 megapixels (decompression-bomb guard) |
| Max PDF pages processed | 10 |
| Preview variant | longest edge ≤ 2048 px, metadata stripped |
| Rate limits | auth: 10/min/IP · uploads: 30/hour/user · analyses+messages: 60/hour/user |

## 6. Agent (v1.1)

A tool-using agent works on one session: the model chooses tools, the server runs them, and every step is logged. Architecture: [AI_AGENT.md](./AI_AGENT.md).

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/sessions/{id}/agent/runs` | `CreateAgentRunRequest` | `200 text/event-stream` (see below) · `503 provider_unavailable` when no agent model is configured · `404` · `422` · `429` |
| GET | `/sessions/{id}/agent/runs` | — | `200 AgentRun[]` (newest first, ≤20) |
| GET | `/sessions/{id}/agent/runs/{run_id}` | — | `200 AgentRunDetail`: the run plus its full tool execution log |

```ts
CreateAgentRunRequest { task: string /*1..2000*/; language?: "ar" | "en"; allow_write?: boolean /* default false */ }
AgentRun {
  id; session_id; task; language;
  status: "running" | "completed" | "step_limit" | "failed";
  provider; model: string | null; mode: "live" | "demo";
  permissions: ("read" | "analyze" | "write")[];
  answer: string | null; error: {code, message} | null;
  step_count; tool_call_count; user_message_id; assistant_message_id;
  duration_ms; created_at; completed_at;
}
AgentRunDetail extends AgentRun { steps: { seq; step; type; tool: string | null; data: object; duration_ms; created_at }[] }
Capabilities.agent: ProviderStatus   // mode "unavailable" until a model is configured
```

**SSE events**, in order:
1. `run_started` `{run, user_message}`
2. Any number of the following, interleaved:
   - `model_reply` `{step, tool_calls[], content}`
   - `tool_call` `{step, id, name, arguments}`
   - `tool_result` `{step, id, name, preview, duplicate, duration_ms}`
   - `tool_error` `{step, id, name, code, message, duration_ms}`
3. Exactly one terminal event:
   - `final` `{run, assistant_message}`, or
   - `error` `{run, assistant_message, code, message}`.

`: keep-alive` comments are sent every 15 s.

The user's task and the agent's answer are also stored as ordinary session `messages` (assistant `provider.provider = "agent"`), so they appear in the interview and feed future conversation memory.

**Permissions:**
- `read` and `analyze` are always granted.
- `write` (`set_tags`, `rename_session`) is granted only when `allow_write` is true for that run.
- Tools outside the granted set are neither offered to the model nor executed.

## 7. v1.2 additions (all additive; existing clients keep working)

| Area | Change | Compatibility |
|---|---|---|
| Readiness | `GET /ready`: `200 {status:"ready", checks:{database, storage}}` or **503** `status:"not_ready"`. `/health` stays liveness | New endpoint (ops; body is not the error envelope) |
| Pages | `GET /sessions/{id}/pages/{n}/image?variant=preview\|thumb`. `TextBlock.page` (1-based; its `box` is relative to that page). `AnalysisResult.visual_pages` (pages whose image a model saw) and `text_pages` (pages whose text was read) | Old stored results parse with `page = 1` and empty page lists |
| Thumbnails | `GET /sessions/{id}/image?variant=thumb` (≤320 px JPEG, cached) | New enum value |
| Grounding | `Message.grounding_analysis_id`: the completed analysis whose summary/text was sent to the model, recorded at answer time | `null` for older answers (never inferred) |
| Errors | `incomplete_media` (500): stored pages of a document are missing; `details.missing_pages`. Malformed `cursor` → 400 `bad_request` `{param: "cursor"}` | New code; clients map unknown codes generically |
| Account recovery | `POST /auth/password-reset/request {email}` → 202 `{status:"accepted", delivery:"outbox"\|"smtp"}` (identical whether or not the account exists) · `POST /auth/password-reset/confirm {token, password}` → 204 (revokes every refresh token) · `POST /auth/email/verify/request` (auth) → 202 · `POST /auth/email/verify/confirm {token}` → 204 · 503 `provider_unavailable` when mail is disabled. `User.email_verified_at`. `Capabilities.account.email_delivery: "disabled"\|"outbox"\|"smtp"` | `outbox` = development only (written to the server's outbox, **not delivered**); UIs must say so |
