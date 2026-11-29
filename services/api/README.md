# ava-api — AI Vision Assistant API

FastAPI service implementing the v1 contract in
[`docs/architecture/API_SPECIFICATION.md`](../../docs/architecture/API_SPECIFICATION.md).
The generated OpenAPI document lives in
[`packages/shared-contracts/openapi.json`](../../packages/shared-contracts/openapi.json).

## Layout

```
ava_api/
  main.py          create_app() factory + module-level `app`
  settings.py      pydantic-settings, env prefix AVA_
  api/             routers: auth, me, sessions, system
  services/        business logic (auth, sessions, ai = analyses+messages, export, serializers)
  db/              SQLAlchemy 2 async models, portable types, engine/session
  media/ingest.py  upload validation + normalisation (magic bytes, bombs, EXIF strip, PDF render)
  storage/         Storage protocol + LocalStorage (S3/MinIO adapter planned)
  engine.py        AnalysisEngine dependency (lazy ava_ai orchestrator, honest fallback)
  deps.py          auth (bearer / cookie + CSRF), rate-limit and resource dependencies
  middleware.py    request id + access log, security headers, body-size limits
  errors.py        uniform {"error": {...}} envelope and handlers
  ratelimit.py     in-memory sliding window (single instance only)
migrations/        Alembic (async env); 0001 = initial schema
scripts/           export_openapi.py
tests/             pytest suite (FakeEngine, Postgres or SQLite)
```

## Run (from the repo root unless noted)

```bash
uv sync --all-packages                      # one .venv for ai/ + services/api/
cp services/api/.env.example services/api/.env   # then edit AVA_DATABASE_URL etc.
cd services/api
uv run alembic upgrade head                 # create/upgrade the schema
uv run uvicorn ava_api.main:app --reload --port 8000
# → http://localhost:8000/api/v1/health, docs at /api/v1/docs (non-prod)
```

Without `.env` the service starts on a local SQLite file (`./var/ava_dev.sqlite3`) with an
ephemeral JWT key — fine for a quick look, use PostgreSQL for real work.

## Migrations

```bash
cd services/api
uv run alembic upgrade head
uv run alembic downgrade base
uv run alembic revision --autogenerate -m "describe change"   # review the file!
uv run alembic check                                          # models == migrations?
```

URL resolution: `-x dburl=...` > `AVA_DATABASE_URL` > settings default.
See [`docs/architecture/DATABASE_DESIGN.md`](../../docs/architecture/DATABASE_DESIGN.md).

## Test

```bash
cd services/api
uv run pytest                                   # SQLite (aiosqlite temp file)
AVA_TEST_DATABASE_URL=postgresql+asyncpg://ava:<password>@localhost:5432/ava_test uv run pytest
uv run pytest --cov=ava_api                     # coverage
uv run ruff check . && uv run ruff format --check .
uv run python scripts/export_openapi.py --check # contract file up to date?
```

Tests never touch a real AI provider: `get_engine` is overridden with `tests/fakes.py:FakeEngine`.
The schema is created once per session from the ORM metadata and every test starts empty.

## Contract notes for clients

- **Transports**: mobile uses `Authorization: Bearer`; web sends `X-AVA-Client: web` and gets
  httpOnly cookies `ava_access` (`Path=/`) and `ava_refresh` (`Path=/api/v1/auth`). Cookie-
  authenticated `POST/PATCH/DELETE` (including `/auth/refresh` and `/auth/logout` via cookie)
  need `X-AVA-CSRF: 1`, else `403 forbidden`. Web refresh/logout: send **no body**.
- **Errors**: always `{"error": {code, message, details, request_id}}`. For
  `validation_error`, `details` is a list `[{loc, msg}]`; otherwise an object or null.
  `429` includes `Retry-After`.
- **Analyses**: provider failures → `201` with `status: "failed"` and `error`;
  capability not configured/reachable → `503 provider_unavailable`, nothing stored.
- **Messages**: always `201`; on AI failure the assistant message has `status: "failed"`,
  `error`, and `content` = the user-safe error text.
- **Images**: `preview` is always JPEG ≤ 2048 px; `original` is a metadata-free full-resolution
  re-encode (PDF: page 1 render). `ImageAsset.width/height` are the full-resolution
  (orientation-corrected) dimensions; boxes are normalised so they apply to either variant.
  Responses carry `ETag`; `If-None-Match` → `304`.
- **Export json**: `{"exported_at", "session": SessionSummary, "analyses": Analysis[]}`.

## Environment variables

See [`.env.example`](.env.example) — every setting in `ava_api/settings.py` maps to `AVA_<NAME>`.

| Variable | Default | Notes |
|---|---|---|
| `AVA_ENV` | `dev` | `prod` requires `AVA_JWT_SECRET`, disables docs, adds HSTS |
| `AVA_DATABASE_URL` | SQLite file | `postgresql+asyncpg://…` |
| `AVA_JWT_SECRET` | ephemeral (dev/test) | ≥ 32 chars |
| `AVA_STORAGE_DIR` | `./var/storage` | LocalStorage root |
| `AVA_CORS_ORIGINS` | none | comma list / JSON list |
| `AVA_COOKIE_SECURE` | `true` | |
| `AVA_MAX_UPLOAD_BYTES` | 15 MiB | also `MAX_IMAGE_PIXELS`, `MAX_PDF_PAGES`, `MAX_QUESTION_CHARS` |
| `AVA_RATE_LIMIT_*` | 10/min/IP auth, 30/h uploads, 60/h AI | `AVA_RATE_LIMIT_ENABLED=false` to disable |

## Operational caveats

- Rate limiter and pdfium lock are per process: run **one worker per instance** or accept
  N× limits until the Redis adapter lands.
- Engine calls are synchronous within the request (timeout `AVA_ENGINE_TIMEOUT_SECONDS`).
- Logs are JSON on stdout with `request_id`/`user_id`; they never contain passwords, tokens,
  image bytes, extracted text, questions or answers (query strings are not logged).
