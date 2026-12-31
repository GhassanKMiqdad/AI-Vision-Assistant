# Remediation and UI/UX Evolution: Working Log

Brief: "AI Vision Assistant — engineering remediation and complete UI/UX evolution" (2026-12-04).

- **Branch:** `claude/friendly-meitner-dqmlfc`. This is the session-mandated development branch, already isolated from `main`.
- **Starting commit:** `f5c4217`. The audit referenced `47e69b2`; newer work (CI fixes, the agent) is preserved on top of it.
- **Push policy:** commits are **local only** until the founder approves a push.

## Phase A: baseline (2026-12-04)

**Environment:** Python 3.13.18 · uv 0.11.32 · Node 22.23.5 · pnpm 10.28.0 · Tesseract 5.3.4 (`ara`, `eng`) · Flutter 3.50.1 / Dart 3.14 · PostgreSQL 16.15. There's no `CLAUDE.md` in the repository.

**Concurrent work:** two sub-agents were still finishing the agent UI in `apps/web` and `apps/mobile`, so the uncommitted changes were limited to those two directories. The web and Flutter baselines are therefore taken **after** that work is integrated, because measuring half-edited trees would be meaningless.

| Check | Result at `f5c4217` |
|---|---|
| `node packages/design-tokens/build.mjs --check` | 60/60 pass |
| `ruff check ai services/api tests` | clean |
| `pytest ai/tests` | 69 passed, **2 failed**: `ProviderTimeout` in the two real-Tesseract tests under load average ≈11 on 4 CPUs (concurrent builds). The same tests passed in 1.3 s at normal load. Re-run once the load drops before drawing conclusions. |
| `pytest services/api/tests` (SQLite) | 119 passed |
| `pytest services/api/tests` (PostgreSQL 16) | 119 passed |
| `pytest tests/integration` | 1 passed |
| `pytest tests/agent_eval` | 7 passed, 1 skipped (live model eval is opt-in) |
| `export_openapi.py --check` | up to date |

## Findings matrix

Status values: **reproduced** · **confirmed by inspection** · **already fixed** · **not reproducible**, then **fixed** with the test that proves it.

| ID | Finding | Initial status | Change | Regression test | Final |
|---|---|---|---|---|---|
| R01 | Mobile private state crosses accounts | **confirmed by inspection** (global providers kept the picked image, retry target and image cache after sign-out) | Drafts, image cache, history and sessions watch `currentIdentityProvider` and are rebuilt when the account changes; uploads are cancelled and carry a generation token; decoded images dropped and speech stopped. Sign-out clears local tokens **before** revoking, and a late token refresh can't restore an ended session (both races found while writing the tests) | `apps/mobile/test/features/reliability_test.dart` → R01 (5, incl. A's upload answering after B signed in, and an on-screen A→B run); live-stack run with two web accounts | **fixed** |
| R02 | Web camera stream lifecycle | **confirmed by inspection** (a stream granted after close was never stopped) | One owner per request; every stream is stopped on close, unmount, retake, late grant and hand-over | `CameraModal.test.tsx` (6) | **fixed** (fake streams; no physical camera tested) |
| R03 | Archive request races / mobile mutation refresh | **confirmed by inspection** | Each request snapshots its filter and a generation; the cursor resets with the filter; pages are deduplicated; pin, rename and delete on the detail screen reach the list, and an unpinned row leaves the Pinned filter | `useSessionList.test.ts` (7), mobile `reliability_test.dart` → R03 (4) | **fixed** |
| R04 | Auth recovery (web logout failure, mobile offline restore) | **confirmed by inspection** | Web: a failed revocation is reported with retry and the user stays signed in while the server still accepts the session. Mobile: offline or 5xx at start keeps the credentials and offers retry; only a 401/403 ends the session. Password reset and e-mail verification added, with wording that matches the real delivery mode | `AuthProvider.test.tsx` (6), `Recovery.test.tsx` (4), mobile R04 (4), e2e `layout.spec.ts` | **fixed** (SMTP delivery itself not tested) |
| R05 | PDF native text bypasses OCR; missing pages; malformed cursor → 500 | **confirmed by inspection** (any non-empty text layer skipped OCR; missing pages `break` silently truncated) and **reproduced** (cursor `[time, 5]` → 500 `AttributeError`) | Text-layer coverage policy (`native_text_sufficient`: ≥20 chars and lines ≥0.75× visible text bands, else OCR + append only layer lines OCR missed; page source `ocr+native_text` + localised note); `IncompleteMedia` (500 `incomplete_media`, lists missing pages, engine never called); cursor shape/type validation before parsing | `ai/tests/test_pdf_text_layer_policy.py` (8: native-only, raster-only, sparse, hybrid, mixed pages, Arabic), `services/api/tests/test_malformed_input.py` (10) | **fixed** |
| R06 | Readiness, quotas vs workers, trusted proxy, durable deletion | **confirmed by inspection**: `/health` 200 with DB down and used by Docker; 2 uvicorn workers × in-process limiter; leftmost (client-controlled) X-Forwarded-For trusted; file deletion after commit only logged on failure (orphans) | `/ready` (503 when DB or storage fails; Docker healthcheck uses it; `/health` stays liveness); default `WEB_CONCURRENCY=1` + startup warning when >1; X-Forwarded-For walked from the right through explicit `AVA_TRUSTED_PROXIES` (settings reject trust without a list), uvicorn `--proxy-headers` removed; `storage_cleanup` outbox committed with the deletion, immediate attempt, exponential backoff, lifespan sweeper incl. start-up recovery (migration 0003); `LocalStorage` creates its root (found: fresh deploy would be not-ready) | `services/api/tests/test_reliability_r06.py` (11) | **fixed** |
| R07 | CI portability + Arabic OCR | **reproduced** earlier (GitHub run: Chromium path; Tesseract 5.5.0 drops Arabic lines) → **fixed** in `b12a05e` | Playwright uses `PW_CHROMIUM`/preinstalled Chromium only if present; missed-line recovery (ink bands → `--psm 7` over a line-height ladder); CI split into independent jobs (`api` incl. PG + SQLite + migrations base↔head + `alembic check` + contract, `ocr`, `integration` + agent eval, `web` incl. `check:api`, `mobile`, `design-tokens`); OCR job records Tesseract version, traineddata packages and fonts, and uploads exact OCR inputs/outputs on failure (`AVA_TEST_ARTIFACTS`) | `test_ocr_line_recovery.py`, `test_arabic_text_is_extracted_in_logical_order`; ai suite **88/88 on Tesseract 5.3.4 and 88/88 on 5.5.0** (Ubuntu 26.04 container) | **fixed** (GitHub run itself not re-run: push not yet approved) |
| R08 | Provider probes, API key passthrough, PDF resource bounds, thumbnails/cache | **confirmed by inspection**: `mode: live` shown whenever configured; all PDF page rasters held in memory, no cumulative bounds; no thumbnails | `ProviderStatus.verified/checked_at` from real requests + bounded cached probes (≤3 s, ≤1/60 s, single-flight) in `/capabilities`; `AVA_VISION_API_KEY` passed only to the api container; incremental PDF processing with shared pixel budget + 422 limits for total pixels / output bytes / time — **measured** peak RSS 520 MB → 159 MB on a 10-page poster PDF; thumbnails (`variant=thumb`, page thumbs). Clients: byte-bounded LRU caches scoped to the identity (mobile 32 MiB), thumbnails in lists | `test_provider_health.py` (6), `test_pdf_bounds.py` (3), `test_thumbnails.py`, `test_pages_and_grounding.py`; `sessionCache.test.ts` (4), mobile R08 (3) | **fixed** |

## Additional defects found during this work

| ID | Finding | Evidence | Fix | Test |
|---|---|---|---|---|
| X01 | Agent run with an empty model answer crashed while saving the failed message (`empty_answer` not in the public `ErrorCode`) | Reported by the web workstream; reproduced (`agent_run_crashed`, pydantic `literal_error`) | Agent-specific codes are kept on the run; messages use `provider_error` + `details.agent_code` | `test_empty_model_answer_is_stored_and_streamed_as_error` |
| X02 | Baseline OCR failures were load-induced | 2 `ProviderTimeout` at load ≈11–17 on 4 CPUs; 79/79 in 3.7 s at normal load | None (environmental) | — |
| X03 | Web: a hydration race (React #418) rebuilt `<html>` and dropped the stored theme | 47 errors in 160 fast loads of the production build | No explicit `<head>` in the root layout; the pre-paint script is the first child of `<body>`. 0 errors in 160 loads after | `layout.spec.ts` "stored theme survives hydration" |
| X04 | **Mobile: the bottom navigation filled the whole screen in the real app** (a stretching `Row` without a height limit). Screen-level goldens didn't include the navigation, so they missed it | New layout test: navigation top at y=0 | `IntrinsicHeight` around the row; whole-app goldens added | `layout_test.dart` (360×800, 390×844, ar + en) |
| X05 | Mobile: overflows with reduced motion (home iris) and at 200% text (session bar, picked PDF) | Overflow of 14, 2.9 and 71 px in new tests | Space reserved for the status line; status moved to the subtitle; document card grows with its text | `screens_test.dart` (30 text-scale cases + PDF) |
| X06 | Web: sideways scroll at 200% text (up to 656 px at 360 px wide); region highlight lost to a resting pointer; navigation hidden after the keyboard closed; toast over the navigation | e2e and visual review | Shrinkable grid tracks and wrapping labels; separate hover and selection; real keyboard detection; toast above the navigation | `layout.spec.ts`, `a11y.spec.ts`, `Plate.test.tsx` |
| X07 | Both clients said "no model looked at the image" for live results stored before `visual_pages` existed | Found in a golden: a live model badge next to that sentence | Nothing is said when the page list wasn't recorded | `Plate.test.tsx`, `layout_test.dart` |
| X08 | "Read text" opened on a line count instead of the text; the web called Tesseract a "live model" | Live-stack run | Opens on the text; badge says "OCR engine" | `Plate.test.tsx`, `layout_test.dart` |
| X09 | Docker Compose didn't pass any mail setting, so password reset couldn't be enabled in containers | Inspection | Mail variables and `AVA_PUBLIC_WEB_URL` passed through; examples and the deployment guide updated | `docker compose config` |
| X10 | Web visual comparisons failed on GitHub (17 tests): the baselines came from another browser build and font stack, which wraps some lines differently | First CI run; the same differences appeared locally in the official Playwright image | Baselines and comparisons moved to the pinned Playwright image (`pnpm e2e:visual`, CI job "Web visual comparisons"); the 1% tolerance is unchanged | 20 passed three times in the image, once with the build made inside it |
| X11 | **Web, slow devices: an upload succeeded but the session never opened, and no progress was shown.** The animated iris updated React state on every frame, without end; on a slow processor those urgent updates kept React from ever finishing a transition. The iris is in the header of every screen, so page changes were exposed too | One e2e test failed in the second CI run; reproduced with the processor slowed 4×, 8× and 12× | The animation paints the SVG and WebGL directly, outside React state; same look | `Iris.test.tsx` (2), `slow-device.spec.ts` (fails on the old build; 20 of 20 runs pass on the new one at 8×) |
| X12 | Live models on a small machine could not have worked: the web proxy cut every request at 30 s; model settings in `services/api/.env` were ignored although the guide said to put them there; the agent ran in Ollama's 4096-token default window; hidden reasoning was left on for the vision model | Preparing the first run on the founder's laptop (GTX 1650, 4 GB). Proxy: HTTP 500 at 30.0 s with a 40 s upstream | Proxy limit 11 min (also the mobile client, for analyses and answers); one `.env` for the API, doctor and evaluations; the same 8192-token window for both models; reasoning off | `test_local_model_settings.py` (4), `proxyTimeout.test.ts`; HTTP 200 after 40.0 s |
| X13 | On Windows the doctor ignored `AVA_TESSERACT_CMD`, reports with Arabic could fail to save, and the Arabic evaluation receipt would render wrongly | Inspection | Configured path used; UTF-8 everywhere; stored images for the evaluation; Windows job in CI | same file; first Windows run (`147ae2c`): engine tests and migrations passed, 152 of 154 API tests passed; the other two assumed Unix paths and permission bits, and were corrected (tests only) |

## Phases

| Phase | Scope | Commits |
|---|---|---|
| A | Baseline and findings | table above |
| B | Reliability: R05–R08 server side, account recovery | `b153fa6` … `52ba291` |
| C–D | Web: R02–R04, R08 and the redesign | `d9c4718`, `9e1bf25` |
| C–D | Mobile: R01, R03, R04, R08 and the redesign | `6f6b8c9` |
| E | Final verification and documentation | the commit that adds this section |

Before/after images: [`docs/assets/redesign`](../assets/redesign/README.md) (fixture data, not model output).

## Final verification (2026-12-22, in the development container)

| Check | Result |
|---|---|
| Design tokens | 88/88 WCAG pairs |
| Ruff · OpenAPI contract · generated web types | clean · up to date · match |
| `pytest ai/tests` | 93 passed (real Tesseract 5.3.4) |
| `pytest services/api/tests` | 154 passed on SQLite, 154 passed on PostgreSQL 16 |
| `pytest tests/integration tests/agent_eval` | 8 passed, 1 skipped (live agent model, opt-in) |
| Web lint · typecheck · unit · build | clean · clean · 106 passed · built |
| Web e2e (ar/en, desktop/phone, axe, layout) | 121 passed, 15 skipped (cases that apply to one viewport only) |
| Web visual comparisons (pinned image) | 20 passed |
| Mobile analyze · tests · `build web --release` | no issues · 158 passed (22 goldens) · built |
| Live stack: real browser → web build → API → PostgreSQL + Tesseract | sign-up, image and 2-page PDF reading, history, sign-out; a second account sees an empty history and can't open the first one's session |

**First GitHub run** (commit `1c14c4e`, 2026-12-22): design tokens, API, OCR, integration + agent evaluation, mobile and the **Android debug build passed**. Web passed everything except the 17 visual comparisons in X10. 

**Second GitHub run** (commit `32db094`): the visual comparisons passed; one e2e test failed and exposed X11. 

**Third GitHub run** (commit `3855e72`): all 7 jobs passed, including the slow-processor test for X11.

**Not verified:** the iOS build (skipped on GitHub; runs on demand), the Android app on a device, a real camera, screen readers on devices, a live vision or agent model, and SMTP delivery.
