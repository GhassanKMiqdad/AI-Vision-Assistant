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
| R01 | Mobile private state crosses accounts | pending review | | | |
| R02 | Web camera stream lifecycle | pending review | | | |
| R03 | Archive request races / mobile mutation refresh | pending review | | | |
| R04 | Auth recovery (web logout failure, mobile offline restore) | pending review | | | |
| R05 | PDF native text bypasses OCR; missing pages; malformed cursor → 500 | **confirmed by inspection** (any non-empty text layer skipped OCR; missing pages `break` silently truncated) and **reproduced** (cursor `[time, 5]` → 500 `AttributeError`) | Text-layer coverage policy (`native_text_sufficient`: ≥20 chars and lines ≥0.75× visible text bands, else OCR + append only layer lines OCR missed; page source `ocr+native_text` + localised note); `IncompleteMedia` (500 `incomplete_media`, lists missing pages, engine never called); cursor shape/type validation before parsing | `ai/tests/test_pdf_text_layer_policy.py` (8: native-only, raster-only, sparse, hybrid, mixed pages, Arabic), `services/api/tests/test_malformed_input.py` (10) | **fixed** |
| R06 | Readiness, quotas vs workers, trusted proxy, durable deletion | **confirmed by inspection**: `/health` 200 with DB down and used by Docker; 2 uvicorn workers × in-process limiter; leftmost (client-controlled) X-Forwarded-For trusted; file deletion after commit only logged on failure (orphans) | `/ready` (503 when DB or storage fails; Docker healthcheck uses it; `/health` stays liveness); default `WEB_CONCURRENCY=1` + startup warning when >1; X-Forwarded-For walked from the right through explicit `AVA_TRUSTED_PROXIES` (settings reject trust without a list), uvicorn `--proxy-headers` removed; `storage_cleanup` outbox committed with the deletion, immediate attempt, exponential backoff, lifespan sweeper incl. start-up recovery (migration 0003); `LocalStorage` creates its root (found: fresh deploy would be not-ready) | `services/api/tests/test_reliability_r06.py` (11) | **fixed** |
| R07 | CI portability + Arabic OCR | **already fixed** in `b12a05e`: conditional Playwright browser; Tesseract 5.5 missed-line recovery verified on 5.3.4 and 5.5. Remaining: CI job separation | | `test_ocr_line_recovery.py`, `test_arabic_text_is_extracted_in_logical_order` | |
| R08 | Provider probes, API key passthrough, PDF resource bounds, thumbnails/cache | partly fixed: server thumbnail variant in `f5c4217`; `AVA_VISION_API_KEY` now passed to the api container only (empty default) | | `test_thumbnails.py` | in progress |

## Additional defects found during this work

| ID | Finding | Evidence | Fix | Test |
|---|---|---|---|---|
| X01 | Agent run with an empty model answer crashed while saving the failed message (`empty_answer` not in the public `ErrorCode`) | Reported by the web workstream; reproduced (`agent_run_crashed`, pydantic `literal_error`) | Agent-specific codes are kept on the run; messages use `provider_error` + `details.agent_code` | `test_empty_model_answer_is_stored_and_streamed_as_error` |
| X02 | Baseline OCR failures were load-induced | 2 `ProviderTimeout` at load ≈11–17 on 4 CPUs; 79/79 in 3.7 s at normal load | None (environmental) | — |
