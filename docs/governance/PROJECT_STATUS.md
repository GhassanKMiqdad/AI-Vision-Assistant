# Project Status

> Updated 2026-11-30 at the end of the foundation session, on branch `claude/friendly-meitner-dqmlfc`. The status vocabulary follows the founder's brief: **Implemented & tested** · **Implemented, not fully tested** · **Partial** · **Planned only** · **Blocked** (external dependency or decision).

## 1. Verification totals (all run in this session)

| Suite | Result |
|---|---|
| Design-token contrast gate | 60/60 WCAG pairs pass (4 themes) |
| AI engine (`ai/tests`, incl. real Tesseract ar/en) | 38 passed |
| API (`services/api/tests`) | 101 passed on PostgreSQL 16 **and** SQLite; ruff clean; coverage about 90% (agent-reported) |
| Cross-stack integration (real API + engine + Tesseract) | 1 vertical-slice test passed |
| Web unit (Vitest) | 33 passed |
| Web E2E (Playwright, mocked API, ar+en, desktop+mobile, axe) | 66 tests. The full run showed 1 intermittent failure, which passed on isolated re-run (18/18 in `flow.spec`). Final full-suite result: see EXECUTION_LOG |
| Web live flow (real browser → web → API → engine) | See EXECUTION_LOG |
| Mobile (`flutter analyze` / `flutter test` / `flutter build web --release`) | 0 issues / 61 passed (incl. 9 goldens) / built |
| Docker | API image built; `compose up db api` healthy with migrations on PostgreSQL 16 |
| OCR benchmark (81 synthetic samples) | CER en 0.0%, ar 1.6%, mixed 6.3% (upper bound; see AI_MODEL_EVALUATION §10) |

## 2. Capability matrix

### Module 01: Image understanding

| Item | Status | Notes |
|---|---|---|
| Upload (web: drop, pick, paste) | Implemented & tested | E2E (mocked) + live flow |
| Camera capture (web `capture`, `getUserMedia`; mobile `image_picker`) | Implemented, not fully tested | No camera in CI/headless; permission strings in manifests untested on device |
| Validation (magic bytes, size, pixel bomb, PDF pages) | Implemented & tested | API tests |
| EXIF/GPS stripping | Implemented & tested | API + integration tests |
| Measurements + quality warnings | Implemented & tested | |
| Scene description (VLM) | **Blocked** (D-01: model host) | Provider code implemented and tested with mocked HTTP; never run against a real model |
| Basic (no-model) report | Implemented & tested | Honest by construction |
| Object boxes | Partial | Drawn only when a VLM returns them; no detector (ADR-010) |

### Module 02: Visual conversation

| Item | Status | Notes |
|---|---|---|
| Ask, follow-ups, history per image, multiple sessions | Implemented & tested | API + web E2E + mobile widget tests |
| Answers from a VLM | **Blocked** (D-01) | Implemented and mock-tested |
| Basic answers quoting extracted text | Implemented & tested | |
| Failed answer keeps the question, retry | Implemented & tested | |

### Module 03: OCR and document intelligence

| Item | Status | Notes |
|---|---|---|
| Arabic + English OCR, reading order, confidence, regions | Implemented & tested | Real Tesseract |
| PDF (text layer or rasterise, ≤10 pages) | Implemented & tested (API) | Mobile has no PDF picker yet |
| Field extraction + document type | Implemented & tested | Heuristic; misses the total on a bilingual receipt |
| Copy / export txt, md, json | Implemented & tested (API, web) | Mobile shares text through the share sheet instead of the export endpoint |
| Handwriting, stylised Arabic | Planned only | Needs a stronger OCR provider (AI_MODEL_EVALUATION §8) |

### Module 04: Visual history

| Item | Status | Notes |
|---|---|---|
| Save, list, search, pin, tag, rename, delete, cursor paging | Implemented & tested | Search is substring matching |
| Delete account (cascade incl. files) | Implemented & tested (API) | |
| Thumbnails | Partial | Clients load the preview variant; no thumbnail size yet |

### Module 05: Accessibility

| Item | Status | Notes |
|---|---|---|
| Semantic structure, labels, live regions, keyboard (web) | Implemented & tested | axe: no serious/critical issues on main screens |
| Text scaling 2.0 (mobile) | Implemented & tested | Widget tests on 5 screens, ar+en |
| High contrast, reduced motion, themes | Implemented & tested | Token gate + UI toggles |
| Speech output | Implemented, not fully tested | Headless browsers have no voices; Arabic voice availability is device-dependent |
| Real screen-reader passes (VoiceOver, TalkBack, NVDA) | Planned only | Manual checklist in ACCESSIBILITY_STANDARD.md |

### Platform and infrastructure

| Item | Status |
|---|---|
| Auth (Argon2id, JWT + rotating refresh, cookie + CSRF, bearer) | Implemented & tested |
| Rate limiting | Implemented & tested (single instance only) |
| Android / iOS builds | **Blocked** (no SDKs in the environment) |
| Web Docker image | Implemented, verification noted in EXECUTION_LOG |
| CI workflow | Implemented, **not yet run on GitHub** |
| Production deployment | Not performed (D-05) |
| E-mail verification, password reset | Planned only (D-04) |

## 3. Next session

See [FINAL_HANDOVER.md](../FINAL_HANDOVER.md) §J for the prioritised list.
