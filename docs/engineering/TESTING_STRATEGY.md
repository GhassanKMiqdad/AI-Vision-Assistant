# Testing Strategy

## 1. Principles

1. **Test behaviour at the contract boundaries.** The API contract (`API_SPECIFICATION.md`) and the engine contract (`ava_ai/contracts.py`) are the most valuable things to pin down. Most tests sit there.
2. **Real dependencies where they're cheap.** We test against real PostgreSQL, real Tesseract, real Pillow/pypdfium2 decoding and a real Chromium. We fake things only when they're expensive or unavailable: a self-hosted VLM, or the network.
3. **Honesty is tested.** Tests assert that `basic` mode never returns objects or claims to see. They also assert that `demo` can't be enabled implicitly and always labels itself, and that UI stamps appear whenever a result isn't `live`.
4. **Accessibility and RTL are tested, not reviewed only.** Automated tests cover axe scans, `dir="rtl"` assertions, a text-scale-2.0 overflow test and semantics labels.
5. **No test relies on a paid service.**

## 2. Layers

| Layer | Tooling | Scope | Where |
|---|---|---|---|
| Static analysis | ruff (Python), ESLint + `tsc --noEmit` (web), `flutter analyze` (mobile) | All code | CI every push |
| Design token gate | `node packages/design-tokens/build.mjs --check` | WCAG contrast of all declared pairs in 4 themes; generated files not stale | CI |
| AI engine unit/integration | pytest, pytest-asyncio, respx | Measurements, real Tesseract OCR (ar/en), RTL order, document fields, provider HTTP parsing and error mapping (mocked), orchestrator pipelines, honesty | `ai/tests` |
| API integration | pytest + httpx ASGI transport, PostgreSQL (`ava_test`) and SQLite | Every endpoint: auth flows, CSRF, ownership isolation, upload sanitisation (spoofing, bombs, EXIF/GPS), pagination/search, analyses and messages success/failure, export, deletion cascades, rate limits, error envelope | `services/api/tests` |
| Cross-stack integration | pytest with the **real orchestrator** + Tesseract, no fakes | Upload a generated Arabic/English text image → OCR analysis returns the expected text; describe returns `basic` mode with no invented objects | `tests/integration` |
| Web unit | Vitest + Testing Library | API client (error mapping, refresh-retry), i18n direction, Plate rendering, upload validation | `apps/web` |
| Web E2E | Playwright (Chromium) with API mocked via `page.route` + axe | Core journey in `ar` and `en`, RTL assertions, accessibility scan, mobile and desktop viewports, screenshots for design review | `apps/web/e2e` |
| Mobile unit/widget | `flutter test` | DTO parsing, API client errors/refresh, RTL rendering, BASIC stamp, failed-message retry, text scale 2.0, iris semantics | `apps/mobile/test` |
| Mobile build check | `flutter build web --release` | Compiles the whole app (Android/iOS builds need SDKs not present in the dev container) | CI / local |
| AI evaluation | `python -m ava_ai.evaluation.run` | OCR CER/WER per language and condition, latency | `ai/evaluation/results` |

## 3. What's deliberately not covered yet

| Gap | Reason | Plan |
|---|---|---|
| Live VLM quality (VQA accuracy, hallucination rate) | No GPU or model in the dev environment; Hugging Face blocked | Run the evaluation harness against a self-hosted Qwen-VL-class model (see AI_MODEL_EVALUATION.md, verification plan) |
| Android/iOS device tests, screen readers on devices | No Android SDK/Xcode or devices here | Add `integration_test` runs on Firebase Test Lab free tier or local devices, plus a manual VoiceOver/TalkBack checklist in ACCESSIBILITY_STANDARD.md |
| Load / performance | Not meaningful before deployment | k6 against a staging stack |
| Security testing beyond unit level | Out of scope for this session | Dependency audit in CI (pip-audit, pnpm audit), then an external penetration test before public launch |

## 4. Running everything locally

See the root `README.md` → "Verify". CI mirrors the same commands in `.github/workflows/ci.yml`.

## 5. Conventions

- Python tests are named `test_<behaviour>`. One assertion focus per test, and an explicit Arabic case wherever text is involved.
- Web E2E specs are parameterised by locale, and every new screen gets an axe scan.
- Flutter: every custom design-system widget gets at least one semantics test.
- Bug fix rule: a failing test first, then the fix.
