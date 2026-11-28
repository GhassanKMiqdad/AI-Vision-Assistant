# Technical Decisions (ADR log)

Each decision records the context, the choice, the alternatives and the consequences. Status values: **Accepted**, **Superseded**, **Proposed**.

---

## ADR-001 Monorepo with per-ecosystem tooling — Accepted

- **Context:** There are three applications (Flutter, Next.js, FastAPI) and an AI engine, plus shared contracts and tokens. A single team has to keep them in lock-step.
- **Decision:** One repository.
  - The Python side is a **uv workspace** (`ai/`, `services/api/`) with one `.venv`.
  - The web app is a standalone pnpm project in `apps/web`.
  - The Flutter app is a standalone pub project in `apps/mobile`.
  - We deliberately avoid a JS meta-build tool (Nx/Turborepo): only one JS app exists, so it would be overhead without benefit.
- **Consequences:** Atomic cross-stack changes are possible. CI runs one job per ecosystem. Revisit if a second JS package appears.

## ADR-002 Deviation from the suggested layout: one AI package — Accepted

- **Context:** The brief suggested `ai/orchestrator`, `ai/vision`, `ai/ocr`, `ai/document-processing` and `ai/evaluation` as separate directories.
- **Decision:** A single importable Python package, `ai/ava_ai/`, with sub-modules for providers (vision, OCR), `documents`, `orchestrator` and `evaluation`.
- **Why:** Separate top-level directories would each need their own packaging and versioning, yet they always ship together. Module boundaries plus a single contract file (`ava_ai/contracts.py`) give the same separation with far less ceremony.

## ADR-003 FastAPI + SQLAlchemy 2 (async) + Alembic + PostgreSQL — Accepted

- **Decision:**
  - FastAPI for the HTTP layer and OpenAPI generation, with SQLAlchemy 2.x async ORM (`asyncpg`) and Alembic migrations.
  - JSON columns use JSONB on PostgreSQL via `with_variant`, so the same models also run on SQLite. SQLite is used only to make the test suite runnable anywhere; it is not supported for production.
- **Alternatives:** SQLModel (thin, but lags SQLAlchemy 2 features); Django (heavier, and its async story is weaker).

## ADR-004 Auth: JWT access + rotating opaque refresh tokens; cookie transport for web — Accepted

- **Decision:**
  - A 15-minute HS256 access JWT, plus 30-day opaque refresh tokens stored **hashed**, rotated on every use, with family-wide revocation when reuse is detected.
  - **Web:** httpOnly `SameSite=Lax` cookies via a same-origin Next.js rewrite proxy, plus a custom-header CSRF check (`X-AVA-CSRF: 1`).
  - **Mobile:** Bearer tokens, with the refresh token held in Keychain/Keystore via `flutter_secure_storage`.
- **Why:** Tokens never touch `localStorage` on the web, and there's one implementation for two transports.
- **Not yet:** OAuth/social login, e-mail verification, password reset, MFA. These are roadmap items and need an e-mail provider decision (see RISKS_AND_OPEN_DECISIONS).

## ADR-005 Synchronous analysis in v1, async-ready schema — Accepted

- **Context:** Tesseract OCR completes in seconds. A self-hosted VLM can take 5–60 s.
- **Decision:**
  - v1 processes analyses synchronously inside the request, with provider timeouts.
  - The schema already reserves `pending`/`processing` status values, so moving to a job queue (arq/RQ/Celery plus a polling or SSE endpoint) changes no client contract except adding states.
- **Consequences:** It's simple and debuggable. A long VLM call holds a worker, which is acceptable at MVP scale.

## ADR-006 Honesty modes are part of the contract — Accepted

- **Decision:** Every analysis and assistant message carries `provider.mode ∈ {live, basic, demo}`, and `/capabilities` reports what's actually configured.
  - Without a vision model, the product runs in **basic** mode: real measurements and real OCR, and an explicit statement that no model looked at the image.
  - **Demo** mode is opt-in (`AVA_DEMO_MODE=true`) and self-labelling.
- **Why:** This enforces the founder rule "never tell users a model processed an image when it did not" structurally, not by convention.

## ADR-007 AI provider abstraction; free self-hosted defaults — Accepted

- **Decision:** These are the interfaces:
  - `VisionLanguageProvider`, `OCRProvider` and `ObjectDetector`, composed by an `Orchestrator` that implements the `AnalysisEngine` protocol. The API depends only on that protocol.
  - The implemented providers are: Tesseract (OCR, live), Ollama (VLM), OpenAI-compatible HTTP (vLLM, LM Studio and llama.cpp server; any paid OpenAI-compatible API only if the founder opts in), basic, and demo.
- **Why:** Zero cost by default. Qwen-VL-class open-weight models can be self-hosted later without code changes, through configuration only.
- **See:** AI_ARCHITECTURE.md and AI_MODEL_EVALUATION.md.

## ADR-008 Tesseract 5 as the MVP OCR baseline — Accepted

- **Decision:** Tesseract 5 LSTM with `ara` and `eng` traineddata.
- **Why:** Apache-2.0, CPU-only, a tiny footprint, real Arabic support, and installable from OS packages.
- **Known limits:** It's weak on handwriting, stylised Arabic fonts, low light and curved text. These limits are surfaced to users through `quality` and `warnings`. Measured CER/WER figures are in AI_MODEL_EVALUATION.md.
- **Upgrade path:** PaddleOCR or an OCR-specialised VLM behind the same interface.

## ADR-009 pypdfium2 for PDFs (not PyMuPDF) — Accepted

- **Decision:** Rasterise PDFs and read their text layer with pypdfium2 (Apache-2.0/BSD-3).
- **Why:** PyMuPDF is AGPL-3.0, which is unsuitable for a closed commercial service without a commercial licence.

## ADR-010 No Ultralytics YOLO in the default stack — Accepted

- **Decision:** Object localisation is a future capability. When it's built, use an Apache-licensed detector (e.g. RT-DETR-family or YOLOX) or VLM-native grounding.
- **Why:** Ultralytics YOLO is AGPL-3.0 or enterprise-licensed.
- **Consequence:** MVP `objects` come only from a VLM (when configured), and boxes are drawn only when the model returned them.

## ADR-011 Web: Next.js App Router, CSS Modules + generated tokens, no UI kit — Accepted

- **Decision:**
  - The App Router with a `/[locale]` segment (Arabic default) and a small in-house dictionary loader instead of an i18n framework.
  - CSS Modules use CSS custom properties generated from `packages/design-tokens/tokens.json`. Logical properties only.
- **Why:** An art-directed identity is hard to achieve through a utility framework or component kit's defaults, and the i18n needs (2 locales, static strings) don't justify a dependency.
- **3D:** three.js via react-three-fiber, lazy-loaded, for the hero Iris only. Everything else uses CSS 3D transforms.

## ADR-012 Mobile: Flutter with Riverpod, go_router, dio — Accepted

- **Decision:**
  - Riverpod for state (testable, no BuildContext coupling), go_router for declarative routing and deep links, and dio for HTTP with interceptors (auth refresh).
  - `flutter_secure_storage` for tokens, `image_picker` for camera and gallery, `flutter_tts` for speech, and `gen-l10n` ARB files for Arabic and English.
- **3D:** The Iris uses a `CustomPainter` with shading (2.5D) and the Exploded View uses `Matrix4` perspective. A full 3D engine isn't justified on mobile for the MVP (APK size, GPU budget alongside the camera).

## ADR-013 Design tokens as code with contrast enforcement — Accepted

- **Decision:** `tokens.json` is the only source. `build.mjs` generates CSS and Dart, and **fails** if any declared text/background pair falls below its WCAG ratio. CI runs it with `--check`, which also detects stale generated files.

## ADR-014 Client-side speech output — Accepted

- **Decision:** Text-to-speech uses the Web Speech API on the web and `flutter_tts` on mobile. Both are free, work on-device, and send no data to servers.
- **Caveat:** Arabic voice availability depends on the OS and browser, so the UI detects missing voices and says so.

## ADR-015 Local filesystem storage behind a storage protocol — Accepted

- **Decision:** A `Storage` protocol with a path-traversal-safe `LocalStorage`. User files live under `users/{user_id}/…` so a single delete wipes a user's data.
- **Future:** An S3-compatible adapter (MinIO for free self-hosting).
- **Metadata:** All stored derivatives are re-encoded with EXIF/GPS removed.

## ADR-016 Branching — Accepted

- `main` holds only the minimal baseline commit (README and `.gitignore`), created because the repository was empty.
- All work happens on the session development branch `claude/friendly-meitner-dqmlfc`. The founder suggested `claude/ai-vision-foundation`, but the execution environment mandates the session branch name. The branch can be renamed on GitHub at review time with no loss.
- Nothing is merged into `main` without founder review.
