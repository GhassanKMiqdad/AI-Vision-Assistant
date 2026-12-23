# Final Handover: Foundation Session

**Project:** AI Vision Assistant · **Branch:** `claude/friendly-meitner-dqmlfc` · **Session:** 2026-11-28 → 2026-11-30

This document is the honest end-of-session record. Status terms follow the brief: *Implemented & tested*, *Implemented, not fully tested*, *Partial*, *Planned only* and *Blocked*. The per-capability matrix is in [`governance/PROJECT_STATUS.md`](governance/PROJECT_STATUS.md), and the chronological evidence is in [`governance/EXECUTION_LOG.md`](governance/EXECUTION_LOG.md).

---

## Update 2026-12-22: remediation and redesign

Sections A–K below describe the foundation session and are kept as a record. Where they differ, this section is current.

- **Done since:** the agent, findings R01–R08, account recovery, the web and mobile redesign, icons and launch screens. Details, tests and results: [`governance/REMEDIATION_LOG.md`](governance/REMEDIATION_LOG.md). Text for a pull request: [`governance/PR_SUMMARY.md`](governance/PR_SUMMARY.md).
- **Closed from §H:** password reset and verification (4), thumbnails, mobile PDF picker and export (6).
- **Still open from §H:** Arabic-Indic digits (1), benchmark realism (2), document heuristics (3), single instance (5), device-only paths (7).
- **Git:** pushed up to `3855e72` on 2026-12-22. Each push needs the founder's approval. No pull request exists.

**Next, in order:**

1. Push the local-model fixes (X12, X13) and confirm that CI is green, including the new Windows job.
2. Run the local model on the founder's machine ([`engineering/LOCAL_AI_SETUP.md`](engineering/LOCAL_AI_SETUP.md)), then the vision and agent evaluations.
3. An iOS build and checks on real devices (camera, speech, TalkBack, VoiceOver).
4. Background jobs before any public deployment with a vision model.
5. A stronger Arabic OCR provider, measured on real photos.

---

## A. Executive summary

The repository was empty. It now contains a working, tested MVP vertical slice of AI Vision Assistant across all three platforms, built around one art-directed identity and one API contract.

- **Product works end to end without mocks.** A real browser drives the production web build against the real FastAPI service and the real AI engine. The flow covers sign-up, upload with metadata stripping, Arabic and English OCR with regions and provenance, document fields, an honest image report, a grounded conversation, and an Arabic RTL archive (`tests/live`, `tests/integration`).
- **AI is modular and honest.** One orchestrator sits behind a stable contract:
  - Tesseract OCR is live.
  - Ollama and OpenAI-compatible vision providers are implemented and mock-tested.
  - Every result is stamped `live`, `basic` or `demo`.
  - Without a vision model the product says so; it never invents objects or descriptions.
- **Design is original:** the "Aperture Atlas" direction (chosen from three explored).
  - A 7-blade iris is both the system-state indicator and the capture target.
  - Images are framed in a viewfinder; results are numbered editorial plates.
  - A 3D exploded view shows exactly what the machine detected, and the conversation is set as an interview.
  - It is implemented natively in both Next.js and Flutter from one generated token set, with an automated WCAG contrast gate.
- **Free-first:** no paid service, API or subscription was used or enabled.
- **The main blocker is a founder decision (D-01).** Real scene descriptions and visual Q&A need a vision-language model host (a GPU you provide, or an authorised paid API). The code path is ready; only configuration is needed.

## B. Repository changes (key paths)

| Path | What |
|---|---|
| `README.md` | Project overview, quick start, verification commands |
| `pyproject.toml`, `uv.lock` | uv workspace (`ai`, `services/api`), ruff + pytest config |
| `ai/ava_ai/` | Engine: `contracts.py`, `orchestrator.py`, `settings.py`, `measure.py`, `documents/`, `providers/` (Tesseract, Ollama, OpenAI-compatible, basic, demo), `evaluation/` |
| `ai/tests/`, `ai/evaluation/results/` | 38 engine tests; OCR benchmark results |
| `services/api/` | FastAPI service `ava_api` (api, services, db, media ingest, storage, security, rate limits), Alembic migration, 101 tests, `.env.example` |
| `packages/shared-contracts/openapi.json` | Exported API contract (CI checks it is fresh) |
| `packages/design-tokens/` | `tokens.json` + `build.mjs` (CSS + Dart generation, contrast gate) |
| `apps/web/` | Next.js 16 app: screens, components, i18n, motion, three.js iris, unit + E2E tests, 32 screenshots |
| `apps/mobile/` | Flutter 3.50 app: screens, custom widgets, l10n (ARB), bundled fonts, 61 tests incl. 9 goldens |
| `tests/integration/`, `tests/live/` | Cross-stack pytest; live browser flow script |
| `infrastructure/docker/` | `api.Dockerfile`, `web.Dockerfile`, `compose.yaml` (+ optional Ollama profile), `.env.example` |
| `.github/workflows/ci.yml` | Tokens, Python (PostgreSQL service + Tesseract), web, mobile jobs |
| `docs/` | 31 documents (below) + live-run screenshots in `docs/assets/live/` |

## C. Product documentation (all written)

| Area | Documents |
|---|---|
| Product | `product/` PRODUCT_VISION, PRODUCT_REQUIREMENTS_DOCUMENT, USER_PERSONAS, USER_JOURNEYS, MVP_SCOPE, INFORMATION_ARCHITECTURE, UX_SPECIFICATION |
| Design | `design/` CREATIVE_DIRECTION, DESIGN_SYSTEM_SPECIFICATION, MOTION_DESIGN_GUIDELINES, INTERACTION_GUIDELINES, ACCESSIBILITY_STANDARD |
| Architecture | `architecture/` SYSTEM_ARCHITECTURE, TECHNICAL_DECISIONS (ADR-001…016), DATABASE_DESIGN, API_SPECIFICATION, AI_ARCHITECTURE, AI_MODEL_EVALUATION |
| Security | `security/` SECURITY_AND_PRIVACY, DATA_RETENTION_POLICY |
| Engineering | `engineering/` DEVELOPMENT_ROADMAP, TASK_BREAKDOWN, TESTING_STRATEGY, ACCEPTANCE_CRITERIA, DEPLOYMENT_GUIDE |
| Governance | `governance/` EXECUTION_LOG, PROJECT_STATUS, RISKS_AND_OPEN_DECISIONS · this FINAL_HANDOVER |

Personas are proto-personas (not yet validated with research). Retention durations are proposals awaiting legal review.

## D. Design work

**Process:** three directions were compared on originality, fit, information clarity, meaningful 3D, accessibility, camera context, Arabic quality and feasibility.
- *Instrument* (optical precision)
- *Atlas* (editorial specimen plates)
- *Prism* (luminous glass): rejected as the generic AI aesthetic.

**Chosen: "Aperture Atlas"**, Instrument's material world plus Atlas's annotation system.

| Element | Purpose | Web | Mobile |
|---|---|---|---|
| **Iris** (7-blade aperture) | System state machine (idle / armed / ingest / analysing *only while a real request is in flight* / resolved / error) and capture target | three.js hero (lazy) + SVG first paint and fallback | `CustomPainter` 2.5D shaded blades |
| **Viewfinder + meta strip** | "The machine is looking at this" | ✓ | ✓ |
| **Plates + numbered annotations** | Findings presented editorially; annotations ↔ regions, drawn **only** when returned | ✓ | ✓ |
| **Exploded view** | 3D layer stack (Source / Perception / Text) for transparency | CSS 3D | `Matrix4` perspective |
| **Interview** | Q&A as a printed interview, not chat bubbles; provenance and BASIC/DEMO stamps | ✓ | ✓ |
| **Motion language** | Focus pull, shutter, detent, ink, recede; token durations/easings; reduced-motion alternatives (≤120 ms crossfades) | ✓ | ✓ |
| **Typography** | Instrument Serif / Noto Naskh Arabic (display), IBM Plex Sans / Plex Sans Arabic (text), Plex Mono (data); Arabic never letter-spaced | `next/font` | bundled OFL fonts |
| **Colour semantics** | Ion = human action, Lumen = machine perception, Iris = machine voice; Obsidian / Paper + high-contrast variants; 60/60 WCAG pairs | generated CSS | generated Dart |

**Quality gate:** I reviewed the screenshots and goldens myself against the 10 criteria. Fixes made after that review:
- Truncated Arabic wordmark.
- Gapped section numbering.
- An unrealistic basic-mode fixture.
- Ambiguous "EXIF ✕" label.
- An untranslated mode badge.
- An English server note inside the Arabic banner.
- Duplicated "BASIC · BASIC" provenance.

The agents' own passes fixed RTL ordering, collisions, clipping and a WebGL rim glare.

## E. Application implementation

| Component | Status | Highlights / limits |
|---|---|---|
| **Flutter mobile** | Implemented & tested (widget/unit/golden); **Android/iOS builds not run** | Riverpod, go_router, dio (single-flight refresh), secure token storage, image_picker, flutter_tts. Arabic default, RTL/LTR, text scale 2.0 tested. No PDF picker yet. |
| **Next.js web** | Implemented & tested (unit, E2E with axe, live flow) | App Router `/[locale]`, cookie auth + CSRF via same-origin proxy, all MVP screens, View Transition upload→session, Web Speech output. Camera (`getUserMedia`) and speech not testable headless. |
| **FastAPI backend** | Implemented & tested (101 tests on PostgreSQL and SQLite) | Contract v1, Argon2id, JWT + rotating refresh with reuse detection, upload sanitising, ownership isolation, rate limits (single instance), uniform errors, export, account deletion cascade. |
| **Database** | Implemented & tested | PostgreSQL 16 schema via Alembic (JSONB results); up/down verified; SQLite supported for tests and dev only. |
| **AI orchestration** | Implemented & tested | Provider protocols, describe/ocr/document pipelines, localised warnings, provenance, timeouts, error mapping. |
| **OCR** | Implemented & tested | Tesseract ara+eng with Arabic arbitration pass, logical RTL order, per-line language, confidence, regions; PDF text layer preferred. |
| **Visual conversation** | Implemented & tested (basic mode); VLM answers **blocked on D-01** | Grounded on latest summary, extracted text, measurements and 12 turns; failed answers keep the question. |

## F. Verification: commands actually run

| Command | Result |
|---|---|
| `node packages/design-tokens/build.mjs --check` | 60/60 contrast pairs pass; generated files fresh |
| `.venv/bin/ruff check ai services/api tests` / `ruff format --check` | clean |
| `.venv/bin/pytest ai/tests` | **38 passed** |
| `.venv/bin/pytest services/api/tests` (SQLite) | **101 passed** |
| `AVA_TEST_DATABASE_URL=postgresql+asyncpg://…/ava_test pytest services/api/tests` | **101 passed** |
| `alembic upgrade head` → `alembic check` → `downgrade base` → `upgrade head` (PostgreSQL) | OK, no drift |
| `python services/api/scripts/export_openapi.py --check` | up to date |
| `.venv/bin/pytest tests/integration` | **1 passed** (real engine + Tesseract) |
| `python -m ava_ai.evaluation.run` | 81 samples; CER en 0.0% / ar 1.6% / mixed 6.3% |
| `apps/web`: `pnpm lint` · `pnpm typecheck` · `pnpm test` · `pnpm build` | 0 problems · OK · **33 passed** · OK |
| `apps/web`: `pnpm e2e` | **66 passed** after the final fixes. One earlier run had a single intermittent failure that passed on rerun |
| `node tests/live/web_live_flow.mjs` (real browser → web → API → engine) | **LIVE FLOW PASSED** |
| `apps/mobile`: `flutter analyze` · `flutter test` · `flutter build web --release` | 0 issues · **61 passed** · built |
| `docker build -f infrastructure/docker/api.Dockerfile` + `docker compose up db api` | built; healthy; migrations applied; Tesseract live in container |
| `docker build -f infrastructure/docker/web.Dockerfile` + full `docker compose up` (db, api, web) | built; web 200, `/`→`/ar`, `/api/v1` proxied to API (health ok, OCR live) |

**Not run, or unavailable here:**
- Android/iOS builds and device tests (no SDK or Xcode).
- The GitHub Actions run itself (CI is written but not yet run on GitHub).
- Any real VLM (no GPU; Hugging Face blocked).
- Screen-reader passes on devices.
- TLS or production deployment (not authorised).

## G. AI model status

- **Selected now:** Tesseract 5 `ara+eng`. It is free, local and implemented.
- **Recommended first vision model:** Qwen3-VL-8B-Instruct (Apache-2.0; fits one 24 GB GPU) via vLLM or Ollama, with Qwen2.5-VL-7B as the baseline.
- **CPU and mobile fallbacks:** Qwen3-VL-2B/4B or Gemma 4 E2B/E4B.
- **OCR upgrade path:** PaddleOCR PP-OCRv5 Arabic, or an OCR-VLM.
- **Detection path:** RF-DETR / D-FINE / RT-DETRv2 (Apache).

| | |
|---|---|
| **Evaluations performed** | Desk evaluation of more than 30 candidates (capability, size, hardware, speed, memory, Arabic evidence, licence, commercial terms, hosting, cost) and a weighted matrix. Measured synthetic OCR benchmark in this repository. |
| **Licence warnings** | **Avoid:** Ultralytics YOLO and PyMuPDF (AGPL), LayoutLMv3 and Qwen2.5-VL-3B (non-commercial). **Conditional:** Surya and Marker (paid above $5M), Llama vision (EU and licence terms). |
| **Integrations implemented** | Tesseract (live), Ollama (mock-tested), OpenAI-compatible (mock-tested), basic, demo (opt-in, self-labelled). |
| **Required to go live** | A GPU host (about 16–24 GB VRAM) and `ollama pull qwen2.5vl:7b` (or a verified Qwen3-VL tag). Then set `AVA_VISION_PROVIDER=ollama` and `AVA_VISION_BASE_URL`. |
| **Remaining blockers** | D-01 (hosting/cost). VLM quality, hallucination and latency must pass the verification plan (§9 of the evaluation) before production. |

## H. Known issues and limitations

1. **Arabic-Indic digits:** Tesseract misreads them in Arabic lines (e.g. ١٢٥ → "III") while reporting high line confidence. Found in the live run; synthetic benchmark CER understates real-world error. Mitigation: a stronger OCR provider (N-06). Until then the UI shows confidence and limitations; we do not "correct" text.
2. **Benchmark realism:** the synthetic OCR numbers are an upper bound. A cited real-document benchmark gives Tesseract about 54% Arabic CER.
3. **Document heuristics** miss the total on a bilingual receipt (18/20 fields).
4. **Enumeration:** registration returns 409 for an existing e-mail. There is no password reset or e-mail verification yet.
5. **Single-instance only:** rate limiting and the PDF lock are in-process (single instance).
6. **Client gaps:** no thumbnail variant; mobile has no PDF picker and shares text instead of using `/export`; plate numbers are derived from session ids.
7. **Untested paths:** web camera (`getUserMedia`), speech output and View Transitions not tested end to end (headless limits). WebGL iris not profiled on low-end devices.
8. **One intermittent web E2E failure** seen once (`flow.spec`, desktop/en). It did not reproduce in three subsequent runs; watch it in CI.
9. **Golden images** depend on font rendering and should be regenerated on the CI runner.
10. **Build-time network:** the web build fetches Google Fonts at build time.

## I. Git information

| | |
|---|---|
| Default branch | `main`: contains only the baseline commit `4e08b1d` (README + .gitignore), created because the repository was empty |
| Development branch | `claude/friendly-meitner-dqmlfc` (session-mandated name; the founder suggested `claude/ai-vision-foundation`, and it can be renamed on GitHub) |
| Pushed | Yes, every commit is pushed to `origin/claude/friendly-meitner-dqmlfc` |
| Commits | Verified, reviewed commits per workstream, interleaved with commits labelled `WIP checkpoint` (auto-saves of agents' in-progress files during the session; superseded by the verified commits that follow them) |
| Pull request | **None created** (not requested). Nothing was merged into `main` |

## J. Next session: prioritised

1. **N-02:** push-triggered CI run on GitHub; fix environment drift (goldens, Playwright browsers).
2. **N-01 (after D-01):** bring up a VLM host and run the VLM verification plan; then **N-05**, async analysis jobs.
3. **N-06:** stronger Arabic OCR provider and a real-photo evaluation set (fixes issue H-1).
4. **N-03 / N-10:** Android and iOS device builds, camera, and TalkBack/VoiceOver passes in Arabic.
5. **N-04 (after D-04):** e-mail verification, password reset, neutral duplicate-registration response.
6. **N-07 / N-08:** thumbnail variant; mobile PDF picker and `/export`.
7. **N-09 / N-12:** Redis limiter, S3/MinIO adapter, retention jobs; dependency and licence audit in CI.

The full backlog is in [`engineering/TASK_BREAKDOWN.md`](engineering/TASK_BREAKDOWN.md).

## K. Founder decisions (only these need you)

| ID | Decision | Recommendation |
|---|---|---|
| **D-01** | How to host a vision-language model (your GPU vs. an authorised paid API) | Self-host Qwen3-VL-8B / Qwen2.5-VL-7B on one 24 GB GPU; keep paid APIs off |
| **D-02** | Repository licence | Proprietary until decided |
| **D-03** | Retention durations and legal jurisdiction (GDPR / Saudi PDPL / UAE PDPL) | Review the proposals in DATA_RETENTION_POLICY.md with counsel |
| **D-04** | E-mail provider (verification and reset) | Free tier of a transactional provider, or self-hosted SMTP |
| **D-05** | Production hosting and budget | One VM with docker compose first |
| **D-06** | Trademark clearance (name, iris mark) | Search in target markets before launch |
| **D-07** | Rename the branch and when to open a PR into `main` | Review, then a PR |
