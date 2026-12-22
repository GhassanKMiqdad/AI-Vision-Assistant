# AI Vision Assistant

**SEE. UNDERSTAND. EXPLORE.** · **انظر. افهم. استكشف.**

AI Vision Assistant is a computer-vision and multimodal assistant. You upload or photograph an image or document, and it reads the text in it, structures documents, measures the image and, once a vision-language model is configured, describes the scene and answers questions about it in a continuing conversation. Analyses are saved, searchable and exportable.

- Arabic is the default language. Both RTL and LTR are fully supported.
- Accessibility is built in from day one.

> **Status:** tested MVP on the development branch; not deployed, and not yet run with a live vision model. See [`docs/governance/PROJECT_STATUS.md`](docs/governance/PROJECT_STATUS.md) for what is implemented, tested, partial or planned, and [`docs/FINAL_HANDOVER.md`](docs/FINAL_HANDOVER.md) for the session handover.

## What works today (free, self-hosted defaults)

| Capability | State |
|---|---|
| Upload / camera capture (web + mobile), validation, EXIF/GPS stripping, PDF | Implemented and tested |
| Text extraction, Arabic + English (Tesseract 5), reading order, confidence, regions | Implemented and tested |
| Document fields (dates incl. Arabic-Indic digits, amounts and currencies, e-mail, phone, URL) | Implemented and tested (heuristic) |
| Image measurements and quality warnings (low light, blur, resolution) | Implemented and tested |
| Visual conversation per image, history, search, export, delete | Implemented and tested |
| **Scene description and visual Q&A by a vision-language model** | **Integration implemented and tested against mocked endpoints; needs a model host** (see *Enable a vision model*) |
| **Agent** with real tools, permissions, a live trace and an execution log | **Implemented and tested with a scripted model; needs a local model** ([setup](docs/engineering/LOCAL_AI_SETUP.md)) |
| Accounts: sign-up, sign-in, password reset, e-mail verification | Implemented and tested (sending needs SMTP) |
| Honest modes: results are stamped `live`, `basic` (no model) or `demo` (opt-in) | Enforced in code and tests |

When no vision model is configured, the product says so: descriptions are labelled measured reports, and nothing is invented.

## Repository layout

```
apps/
  web/            Next.js 16 + TypeScript web app (Arabic/English, RTL/LTR)
  mobile/         Flutter 3.50 app for Android + iOS (web target used for CI compile checks)
services/
  api/            FastAPI service (package ava_api): auth, sessions, uploads, analyses, conversation
ai/               AI engine (package ava_ai): orchestrator, providers, OCR, documents, evaluation
packages/
  design-tokens/  tokens.json → generated CSS + Dart, with a WCAG contrast gate
  shared-contracts/ openapi.json exported from the API (single source of truth for clients)
infrastructure/docker/  Dockerfiles + compose (postgres, api, web, optional ollama)
tests/
  integration/    real API + real AI engine + Tesseract vertical slice (pytest)
  live/           real browser → web → API → engine flow (Playwright script)
docs/             product, design, architecture, security, engineering, governance
```

## Quick start (local development)

**Prerequisites:** Python 3.12+, [uv](https://docs.astral.sh/uv/), Node 22 + pnpm 10, Flutter 3.50 (for mobile), Tesseract 5 with `ara` and `eng` data, and optionally PostgreSQL 16.

On Debian/Ubuntu, install Tesseract with:

```bash
sudo apt-get install tesseract-ocr tesseract-ocr-ara tesseract-ocr-eng
```

### Python (AI engine + API)

Install dependencies once:

```bash
uv sync --all-packages --all-extras
```

Then, from `services/api`, apply migrations and start the API. The default database is SQLite under `./var`; set `AVA_DATABASE_URL` for PostgreSQL.

```bash
cd services/api
```

```bash
../../.venv/bin/alembic upgrade head
```

```bash
../../.venv/bin/uvicorn ava_api.main:app --reload --port 8000
```

The API docs are then at <http://localhost:8000/api/v1/docs>.

### Web

```bash
cd apps/web && pnpm install && pnpm dev
```

This serves <http://localhost:3000> and redirects to `/ar`. `/api/v1` is proxied to `AVA_API_URL`, which defaults to `http://localhost:8000`.

### Mobile

```bash
cd apps/mobile && flutter pub get
```

```bash
flutter run --dart-define=AVA_API_URL=http://10.0.2.2:8000
```

That address is for the Android emulator; use your machine's LAN IP for a physical device.

### Everything in containers

```bash
cp infrastructure/docker/.env.example infrastructure/docker/.env
```

Fill in the secrets in `infrastructure/docker/.env`, then:

```bash
docker compose -f infrastructure/docker/compose.yaml --env-file infrastructure/docker/.env up --build
```

[`docs/engineering/DEPLOYMENT_GUIDE.md`](docs/engineering/DEPLOYMENT_GUIDE.md) has the full guide.

## Enable a vision model (free, self-hosted)

The engine speaks to **Ollama** or any **OpenAI-compatible** server (vLLM, LM Studio, llama.cpp). On a GPU machine:

```bash
ollama pull qwen2.5vl:7b
```

```bash
export AVA_VISION_PROVIDER=ollama AVA_VISION_BASE_URL=http://<gpu-host>:11434
```

`/api/v1/capabilities` then reports `vision.mode: "live"`, with `verified: true` once the model has answered. Model choice, licences and hardware are covered in [`docs/architecture/AI_MODEL_EVALUATION.md`](docs/architecture/AI_MODEL_EVALUATION.md). No paid API is used unless you configure one.

## Verify

| Area | Command |
|---|---|
| Design tokens (contrast + freshness) | `node packages/design-tokens/build.mjs --check` |
| Python lint | `.venv/bin/ruff check ai services/api tests` |
| AI engine tests | `.venv/bin/pytest ai/tests` |
| API tests (SQLite) | `.venv/bin/pytest services/api/tests` |
| API tests (PostgreSQL) | `AVA_TEST_DATABASE_URL=postgresql+asyncpg://… .venv/bin/pytest services/api/tests` |
| Cross-stack integration + agent evaluation | `.venv/bin/pytest tests/integration tests/agent_eval` |
| OpenAPI contract fresh | `.venv/bin/python services/api/scripts/export_openapi.py --check` |
| Web | `cd apps/web && pnpm lint && pnpm typecheck && pnpm test && pnpm build && pnpm e2e` |
| Mobile | `cd apps/mobile && flutter analyze && flutter test && flutter build web --release` |

CI runs the same checks: [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

## Documentation map

| Area | Documents |
|---|---|
| Product | `docs/product/`: vision, PRD, personas, journeys, MVP scope, IA, UX spec |
| Design | `docs/design/`: **creative direction (Aperture Atlas)**, design system, motion, interaction, accessibility |
| Architecture | `docs/architecture/`: system, ADRs, API spec, database, AI architecture, model evaluation |
| Security | `docs/security/`: security and privacy, data retention |
| Engineering | `docs/engineering/`: roadmap, task breakdown, testing strategy, acceptance criteria, deployment |
| Governance | `docs/governance/`: execution log, project status, risks and open decisions |

## Principles

- **Free-first:** no paid service is used by default.
- **Honest AI:** provenance on every result; a result is never presented as a model's output unless a model produced it.
- **Privacy:** metadata stripped, per-user isolation, full deletion, no training on user content.

## Licence

**Not yet decided** (founder decision D-02). Until then, all rights reserved.
