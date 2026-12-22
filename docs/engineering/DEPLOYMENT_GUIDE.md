# Deployment Guide

> **Status:** No deployment has been performed. Production deployment needs founder authorisation (D-05 in RISKS_AND_OPEN_DECISIONS.md). This guide describes the supported, free-first path and records what has actually been verified.

## 1. Topology

```
Internet ──TLS──► reverse proxy (Caddy / nginx; free Let's Encrypt certs)
                    ├── /            → web  (Next.js, :3000)  ── /api/v1 rewrite ──► api
                    └── /api/v1      → api  (FastAPI, :8000)   ← mobile apps call this
                                         ├── PostgreSQL 16 (volume db-data)
                                         ├── LocalStorage (volume api-storage)
                                         └── optional: Ollama / vLLM on a GPU host
```

A single small VM (2 vCPU, 4 GB RAM) runs everything except the vision model. A vision-language model needs a GPU host (about 16–24 GB VRAM for a 7–8B model). AI_MODEL_EVALUATION.md §8.3 has the cost classes.

## 2. Single-node with Docker Compose

```bash
cp infrastructure/docker/.env.example infrastructure/docker/.env
```

Edit `.env` and set `AVA_DB_PASSWORD` and `AVA_JWT_SECRET`. Generate each value with:

```bash
python -c "import secrets;print(secrets.token_urlsafe(48))"
```

Then build and start the stack:

```bash
docker compose -f infrastructure/docker/compose.yaml --env-file infrastructure/docker/.env up --build -d
```

The web app is then on `http://localhost:3000`. The API runs migrations on start (`alembic upgrade head`), drops root to uid 10001, and exposes two checks: `/api/v1/health` (the process is alive) and `/api/v1/ready` (503 when the database or storage doesn't work). Docker's healthcheck and any load balancer should use `/ready`.

### Enabling a self-hosted vision model (free software; needs your GPU)

```bash
docker compose -f infrastructure/docker/compose.yaml --env-file infrastructure/docker/.env --profile vlm up -d
```

```bash
docker compose -f infrastructure/docker/compose.yaml exec ollama ollama pull qwen2.5vl:7b
```

Then set `AVA_VISION_PROVIDER=ollama` (and optionally `AVA_VISION_MODEL`) in `.env`, and recreate the api service. `/api/v1/capabilities` will then report `vision.mode = "live"`, and `verified: true` once a probe or a real request has succeeded.

## 3. Production checklist

| Item | Requirement |
|---|---|
| Secrets | `AVA_JWT_SECRET` ≥ 32 chars and DB password from a secret store; never in git (`.env` is git-ignored) |
| `AVA_ENV=prod` | Enforces the JWT secret, disables `/api/v1/docs`, forbids `*` CORS |
| TLS | Terminate at the reverse proxy; keep `AVA_COOKIE_SECURE=true`; behind a proxy set `AVA_TRUST_PROXY_HEADERS=true` **and** `AVA_TRUSTED_PROXIES` to the proxies' IPs or CIDRs (the API refuses to start without the list) |
| Account mail | `AVA_MAIL_DELIVERY=smtp` with `AVA_SMTP_HOST`, `AVA_MAIL_FROM` and `AVA_PUBLIC_WEB_URL`. While it is `disabled`, the apps say that password reset isn't available |
| Live vision model | Analyses run inside the request, so prod refuses to start with one unless `AVA_ALLOW_SYNC_VISION_IN_PROD=true`. Accept that for a private deployment; public use needs background jobs first |
| Same-origin web | Serve web and `/api/v1` from the same origin so cookies stay `SameSite=Lax` and CORS stays closed |
| Mobile | Build with `--dart-define=AVA_API_URL=https://<your-domain>` |
| Storage | Back up `api-storage` and `db-data` volumes together (session rows reference files) |
| Scale | One API container with one worker (`WEB_CONCURRENCY=1`, the default): rate limits and the PDF lock are in-process (R-06). Use Redis before running replicas |
| Logs | JSON to stdout; no content or PII is logged. Set a retention period per DATA_RETENTION_POLICY.md |
| Fonts | The web build downloads Google Fonts at build time; the build host needs internet access |

## 4. Mobile release (not performed)

- **Android:**

  ```bash
  flutter build appbundle --dart-define=AVA_API_URL=https://...
  ```

  Needs the Android SDK and an upload keystore (not in this repository).
- **iOS:**

  ```bash
  flutter build ipa --dart-define=AVA_API_URL=https://...
  ```

  Needs macOS, Xcode and an Apple developer account. The paid Apple account is a founder decision.

## 5. Building behind a TLS-intercepting proxy

The API Dockerfile accepts an optional BuildKit secret named `ca`, which holds an extra CA bundle for pip/uv:

```bash
docker build --network host --build-arg HTTPS_PROXY=$HTTPS_PROXY \
  --secret id=ca,src=/path/to/ca-bundle.crt \
  -f infrastructure/docker/api.Dockerfile -t ava-api .
```

Without the secret the build behaves normally. Once images are prebuilt like this, run `docker compose ... up --no-build` to use them.

## 6. Verification record

| Check | Result |
|---|---|
| API image builds (`api.Dockerfile`, Ubuntu 24.04 + Python 3.12 + Tesseract ara/eng) | **Verified** 2026-11-29: 875 MB image |
| `docker compose up db api`: migrations on PostgreSQL 16, `/health` → `database: ok`, `/capabilities` → Tesseract 5.3.4 ara+eng `live`, vision `basic` | **Verified** 2026-11-29 |
| Web image (`web.Dockerfile`, 1.13 GB) | **Verified** 2026-11-30: built |
| Full stack `docker compose up` (db + api + web): web 200, `/` → `/ar`, `/api/v1/health` and `/capabilities` proxied through the web container to the API | **Verified** 2026-11-30 |
| TLS / reverse proxy / real domain | **Not performed** (needs D-05) |
| Android / iOS store builds | **Not performed** (no SDKs or accounts in the dev environment) |
