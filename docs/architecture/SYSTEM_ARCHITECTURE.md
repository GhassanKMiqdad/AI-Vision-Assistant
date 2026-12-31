# System Architecture

> This document describes the system **as built on the development branch**. Planned elements are marked *(planned)*. For decision rationale see [TECHNICAL_DECISIONS.md](./TECHNICAL_DECISIONS.md).

## 1. Context

```mermaid
flowchart LR
  U1([Person · phone]) --> M[Flutter app<br/>apps/mobile]
  U2([Person · browser]) --> W[Next.js app<br/>apps/web]
  W -- same-origin /api/v1 rewrite<br/>httpOnly cookies + CSRF header --> A
  M -- HTTPS /api/v1<br/>Bearer + refresh --> A[FastAPI service<br/>services/api]
  A --> DB[(PostgreSQL)]
  A --> FS[(Object storage<br/>LocalStorage now · S3/MinIO planned)]
  A --> E[AI engine<br/>ai/ava_ai Orchestrator]
  E --> T[Tesseract 5<br/>ara+eng · local]
  E -. optional .-> O[Ollama / vLLM / OpenAI-compatible<br/>self-hosted VLM]
  M -. on-device .-> TTS1[flutter_tts]
  W -. on-device .-> TTS2[Web Speech API]
```

## 2. Containers and responsibilities

| Container | Responsibility | Does NOT do |
|---|---|---|
| **Flutter app** | Capture/pick images, client-side validation, session UI, interview, history, settings, TTS, secure token storage | Any AI inference (planned: on-device models later) |
| **Next.js app** | Same product on the web: workspace, session, archive, settings. Server-side only for the API rewrite and static/i18n rendering | Business rules (it holds no data of its own) |
| **FastAPI service** | Auth, ownership, upload validation & sanitisation, storage, persistence, orchestration calls, export, rate limits, errors, OpenAPI | Model-specific logic (that lives behind `AnalysisEngine`) |
| **AI engine (`ava_ai`)** | Provider selection, preprocessing for models, OCR, VLM calls, document structuring, measurements, warnings, provenance | Persistence, auth, HTTP API |
| **PostgreSQL** | Users, refresh tokens (hashed), sessions, analyses (JSONB results), messages | Binary files |
| **Object storage** | Sanitised originals + previews, per-user prefixes | — |

## 3. Request flows

### 3.1 Upload → describe

```mermaid
sequenceDiagram
  participant C as Client (web/mobile)
  participant A as API
  participant I as media.ingest
  participant S as Storage
  participant D as DB
  participant E as Orchestrator
  C->>A: POST /sessions (multipart file)
  A->>I: sniff magic bytes, size, decode (pixel-bomb guard), EXIF strip, preview ≤2048, PDF raster+text
  I-->>A: PreparedImage + metadata
  A->>S: put original + preview (users/{uid}/sessions/{sid}/…)
  A->>D: insert session
  A-->>C: 201 SessionDetail
  C->>A: POST /sessions/{id}/analyses {kind:"describe"}
  A->>E: analyse(describe, PreparedImage, language)
  E->>E: measurements + OCR (Tesseract) + VLM if configured, else basic mode
  E-->>A: AnalysisOutcome(result, provider{mode}, duration)
  A->>D: insert analysis (completed|failed)
  A-->>C: 201 Analysis
```

### 3.2 Conversation

1. The API persists the user message first, so the question is never lost.
2. The API builds an `AnswerContext`: the latest completed summary, the full text, the measurements, and the last 12 turns.
3. It calls `engine.answer(...)`, then persists the assistant message.
4. If the call fails, the assistant message is stored with `status:"failed"` and a structured `error`.

## 4. Cross-cutting concerns

| Concern | Mechanism |
|---|---|
| Contracts | API spec → FastAPI schemas (reusing `ava_ai.contracts` models) → exported `packages/shared-contracts/openapi.json` → web TS types / Flutter DTOs |
| Design tokens | `packages/design-tokens/tokens.json` → `build.mjs` → `apps/web/src/styles/tokens.css` + `apps/mobile/lib/core/theme/tokens.g.dart` |
| i18n | Arabic default; web dictionaries per locale; Flutter ARB gen-l10n; API returns localised warnings/summaries per request `language` |
| Errors | Uniform envelope `{error:{code,message,details,request_id}}`; clients map `code` → localised copy |
| Observability | Structured JSON logs with request id; no content/PII in logs. *(planned: OpenTelemetry traces, metrics)* |
| Security | See [SECURITY_AND_PRIVACY.md](../security/SECURITY_AND_PRIVACY.md) |

## 5. Deployment topology (target)

See [DEPLOYMENT_GUIDE.md](../engineering/DEPLOYMENT_GUIDE.md).

- **Single-node, free-first:** `docker compose` runs postgres, api (uvicorn with Tesseract in the image) and web (Next.js standalone build), plus an optional `ollama` profile on a GPU host.
- **Scale-out path *(planned)*:**
  - Stateless API replicas behind a reverse proxy.
  - Redis for rate limits and the job queue, with async analysis workers.
  - S3-compatible storage.
  - A separate GPU inference pool for the VLM.

## 6. Future capabilities (architected, not built)

| Capability | Where it plugs in |
|---|---|
| Continuous camera analysis | New streaming endpoint + `ObjectDetector`/VLM at reduced frame rate; client-side frame sampling |
| Object localisation | `ObjectDetector` provider (Apache-licensed detector) → `DetectedObject.source = "detector"` |
| Async jobs | Analysis `status` pending/processing already in schema; add queue + SSE |
| Collections/folders | `tags` today; a `collections` table later |
| On-device models | Mobile provider implementing the same result contract locally |
