# Risks and Open Decisions

## A. Decisions that need the founder

Only items that genuinely require founder authority are listed. Everything else was decided autonomously and recorded in `docs/architecture/TECHNICAL_DECISIONS.md`.

| ID | Decision | Why it needs you | Recommendation | Blocking? |
|---|---|---|---|---|
| D-01 | **Vision-language model hosting.** Self-host an open-weight VLM (needs a GPU machine you provide or rent), or authorise a paid API | Costs money, or needs hardware you control | Self-host a Qwen-VL 7B-class model via Ollama/vLLM on one ~24 GB GPU; keep paid APIs disabled (see AI_MODEL_EVALUATION.md) | Blocks *live* image descriptions and visual Q&A. Everything else works in basic mode. |
| D-02 | **Software licence** for this repository (proprietary vs open source) | Legal/commercial | Proprietary "All rights reserved" until decided. No LICENSE file was added on purpose. | No |
| D-03 | **Data retention durations** and legal jurisdiction (GDPR / Saudi PDPL / UAE PDPL…) | Legal | Defaults proposed in DATA_RETENTION_POLICY.md; confirm with counsel | Before public launch |
| D-04 | **E-mail provider** for verification and password reset | May cost money; needs a domain | A free tier of a transactional provider, or self-hosted SMTP | Before public launch |
| D-05 | **Production hosting** target and budget | Billing | Single VM with docker compose first (see DEPLOYMENT_GUIDE.md) | Before any deployment |
| D-06 | **Brand / trademark clearance** for "AI Vision Assistant" and the iris mark | Legal | A trademark search in target markets | Before public launch |
| D-07 | **Branch naming / merge.** Rename `claude/friendly-meitner-dqmlfc` to `claude/ai-vision-foundation` and decide when to merge to `main` | Repository governance | Review, then open a PR into `main` | No |

## B. Risks

| ID | Risk | Likelihood | Impact | Mitigation in place | Next step |
|---|---|---|---|---|---|
| R-01 | Without a VLM the product's "understanding" value is limited to measurements and OCR | High (until D-01) | High | Honest basic mode, clearly communicated in UI; architecture ready for VLMs | Decide D-01; run the VLM evaluation |
| R-02 | Tesseract Arabic accuracy is insufficient for stylised fonts, handwriting or photos | Medium | Medium | Quality report + warnings; OCR provider interface | Evaluate PaddleOCR / an OCR-VLM on a real Arabic set |
| R-03 | VLM hallucination presented as fact | Medium | High | Provenance stamps; boxes only when returned; structured output validation | Hallucination-rate benchmark; "uncertain" phrasing in prompts; user feedback control |
| R-04 | Prompt injection via text inside images (e.g. "ignore instructions") | Medium | Medium | System prompts treat image text as data. The agent's tools are limited to the user's own session; changing tools need the user's `allow_write`; an injection scenario is in `tests/agent_eval` | Red-team prompts in the evaluation set |
| R-05 | Synchronous analysis blocks workers on slow VLMs | Medium | Medium | Provider timeouts; async-ready schema | Job queue (ADR-005) when a VLM is enabled |
| R-06 | In-memory rate limiting doesn't hold across replicas | Certain when scaled | Low now | Documented single-instance limitation | Redis-backed limiter |
| R-07 | Arabic TTS voice unavailable on some devices/browsers | High | Low | Detection + explanatory message | Optionally a self-hosted TTS later |
| R-08 | Android/iOS builds not verified in this environment | Certain | Medium | `flutter analyze`, widget tests and a web release build pass | Build on a machine with Android SDK/Xcode; device testing |
| R-09 | Licence contamination from AGPL components (YOLO, PyMuPDF) | Low (avoided) | High | ADR-009, ADR-010 | Add a licence check (pip-licenses) to CI |
| R-10 | Fonts fetched from Google at build time (web) or runtime (mobile, `google_fonts`) | Medium | Low | All are OFL fonts | Bundle font files for offline/production builds |
