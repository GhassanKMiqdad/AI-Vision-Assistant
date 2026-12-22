# Project Status

> Updated 2026-12-22 after the remediation and redesign, on branch `claude/friendly-meitner-dqmlfc`. The status vocabulary follows the founder's brief: **Implemented & tested** · **Implemented, not fully tested** · **Partial** · **Planned only** · **Blocked** (external dependency or decision).

## 1. Verification totals

Current results, and what was not verified, are in [`REMEDIATION_LOG.md`](REMEDIATION_LOG.md) → *Final verification*. In short: ai 93, API 154 (SQLite and PostgreSQL), integration + agent evaluation 8, web unit 106, web e2e 121, web visual 20, mobile 158, all passing. Earlier measurements that still stand: OCR benchmark on 81 synthetic samples (CER en 0.0%, ar 1.6%, mixed 6.3%, an upper bound) and the Docker Compose stack (2026-11-30, not rebuilt since).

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
| PDF (text layer or OCR per page, ≤10 pages, page browsing) | Implemented & tested | Vision models see the first page only; the apps say so |
| Field extraction + document type | Implemented & tested | Heuristic; misses the total on a bilingual receipt |
| Copy / export txt, md, json | Implemented & tested | |
| Handwriting, stylised Arabic | Planned only | Needs a stronger OCR provider (AI_MODEL_EVALUATION §8) |

### Module 04: Visual history

| Item | Status | Notes |
|---|---|---|
| Save, list, search, pin, tag, rename, delete, cursor paging | Implemented & tested | Search is substring matching |
| Delete account (cascade incl. files) | Implemented & tested (API) | |
| Thumbnails | Implemented & tested | |

### Module 05: Accessibility

| Item | Status | Notes |
|---|---|---|
| Semantic structure, labels, live regions, keyboard (web) | Implemented & tested | axe: no serious/critical issues on main screens |
| Text scaling 2.0 (mobile) | Implemented & tested | Widget tests on 5 screens, ar+en |
| High contrast, reduced motion, themes | Implemented & tested | Token gate + UI toggles |
| Speech output | Implemented, not fully tested | Headless browsers have no voices; Arabic voice availability is device-dependent |
| Real screen-reader passes (VoiceOver, TalkBack, NVDA) | Planned only | Manual checklist in ACCESSIBILITY_STANDARD.md |

### Module 06: Agent

| Item | Status | Notes |
|---|---|---|
| Tools with permissions, streamed runs, execution log | Implemented & tested | 11 tools; changes need the user's permission; arithmetic is done in code |
| Runs with a real local model | **Blocked** (needs the founder's machine) | The harness passes with a scripted policy, which does not measure a model |

### Platform and infrastructure

| Item | Status |
|---|---|
| Auth (Argon2id, JWT + rotating refresh, cookie + CSRF, bearer) | Implemented & tested |
| Rate limiting | Implemented & tested (single instance only) |
| Android / iOS builds | **Blocked** (no SDKs in the environment) |
| Web Docker image | Implemented & tested (built; full compose stack verified) |
| CI workflow | Ran on GitHub on 2026-12-22: all jobs passed except Web; its two causes are fixed (X10, X11), and **the X11 fix has not run there yet** |
| Production deployment | Not performed (D-05) |
| E-mail verification, password reset | Implemented & tested; SMTP delivery not tested (D-04) |
| Readiness check, durable file deletion, trusted proxies | Implemented & tested |
| Launcher icons and launch screens | Implemented; the Android build passes, iOS not built |

## 3. Next session

See [FINAL_HANDOVER.md](../FINAL_HANDOVER.md) → *Update 2026-12-22*.
