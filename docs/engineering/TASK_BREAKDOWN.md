# Task Breakdown

The working backlog after the foundation session. IDs are stable; status is one of `done`, `next` or `later`. Priorities: **P0** blocks launch, **P1** is needed for beta, **P2** is improvement. "Founder" marks items that need a decision listed in RISKS_AND_OPEN_DECISIONS.md.

## Done in the foundation session

| ID | Task | Evidence |
|---|---|---|
| F-01 | Repository baseline, monorepo layout, uv workspace | commits on `claude/friendly-meitner-dqmlfc` |
| F-02 | Creative direction (3 explored, Aperture Atlas chosen), tokens + contrast gate | `docs/design/CREATIVE_DIRECTION.md`, `packages/design-tokens` |
| F-03 | API contract v1 + engine contract | `API_SPECIFICATION.md`, `ai/ava_ai/contracts.py`, `openapi.json` |
| F-04 | AI engine: orchestrator, Tesseract, VLM providers, basic/demo, documents, evaluation | `ai/`, 38 tests |
| F-05 | FastAPI service: auth, sessions, analyses, conversation, export, limits | `services/api/`, 101 tests |
| F-06 | Web app: all MVP screens, motion, 3D iris, i18n/RTL, a11y | `apps/web/`, 33 unit + 66 E2E |
| F-07 | Flutter app: all MVP screens, custom widgets, i18n/RTL, a11y | `apps/mobile/`, 61 tests |
| F-08 | Cross-stack integration test, OCR benchmark | `tests/integration`, `ai/evaluation/results` |
| F-09 | Docker images + compose, CI workflow, documentation set | `infrastructure/`, `.github/`, `docs/` |

## Next

| ID | P | Task | Area | Depends on |
|---|---|---|---|---|
| N-01 | P0 | Provision a GPU host and run Qwen3-VL-8B / Qwen2.5-VL-7B via Ollama or vLLM; run the VLM verification plan (VQA accuracy, hallucination rate, latency) | AI | **Founder D-01** |
| N-02 | P0 | Run CI on GitHub; fix any environment drift (golden images rendered on CI fonts, Playwright browsers) | DevOps | — |
| N-03 | P0 | Build and test Android/iOS on real devices; verify camera, permissions, TalkBack/VoiceOver in Arabic | Mobile | Android SDK / Xcode |
| N-04 | P0 | E-mail verification + password reset; neutral response on duplicate registration (enumeration) | API | **Founder D-04** |
| N-05 | P1 | Async analysis jobs (queue + polling/SSE) before enabling slow VLMs | API/AI | N-01 |
| N-06 | P1 | Stronger Arabic OCR provider (PaddleOCR PP-OCRv5 or OCR-VLM) behind `OCRProvider`; real-photo evaluation set | AI | — |
| N-07 | P1 | Thumbnail variant (`variant=thumb`) to cut archive bandwidth | API + clients | — |
| N-08 | P1 | Mobile PDF picker; use the `/export` endpoint for downloads | Mobile | — |
| N-09 | P1 | Redis-backed rate limiter; S3/MinIO storage adapter; scheduled retention jobs | API | D-03, D-05 |
| N-10 | P1 | Manual screen-reader passes (NVDA, VoiceOver, TalkBack) in Arabic and English | A11y | N-03 |
| N-11 | P1 | Fix the bilingual-receipt total extraction miss; add more document templates | AI | — |
| N-12 | P1 | Dependency and licence audit in CI (pip-audit, pnpm audit, pip-licenses) | Security | — |
| N-13 | P2 | Plate sequence numbers from the API (clients currently derive them from session ids) | API + clients | — |
| N-14 | P2 | Profile the WebGL iris on low-end devices; cache blade geometry | Web | — |
| N-15 | P2 | Object detector provider (Apache-licensed RT-DETR-family / RF-DETR base) | AI | N-01 |
| N-16 | P2 | Continuous camera analysis (streaming), collections, sharing | Product | N-05 |
