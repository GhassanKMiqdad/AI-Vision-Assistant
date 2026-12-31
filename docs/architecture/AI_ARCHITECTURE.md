# AI Architecture

> **As built** on the development branch, in package `ai/ava_ai`. Every claim here is backed by code and by tests in `ai/tests` (38 tests, all passing; see the execution log). Model *choices* and licences are in [AI_MODEL_EVALUATION.md](./AI_MODEL_EVALUATION.md).

## 1. Shape

```mermaid
flowchart TB
  API[ava_api services] -->|AnalysisEngine protocol| ORC[Orchestrator]
  ORC --> MEAS[measure.py<br/>brightness · contrast · sharpness · colours]
  ORC --> OCR{{OCRProvider}}
  ORC --> VLM{{VisionLanguageProvider}}
  ORC --> DET{{ObjectDetector}}
  ORC --> DOC[documents/structure.py<br/>fields + doc type]
  OCR --> TESS[TesseractOCR · ara+eng · live]
  OCR --> NOCR[NullOCR · unavailable]
  VLM --> OLL[OllamaVisionProvider · live]
  VLM --> OAI[OpenAICompatibleVisionProvider · live]
  VLM --> BAS[BasicVisionProvider · basic]
  VLM --> DEM[DemoVisionProvider · demo, opt-in]
  DET --> NDET[NullDetector · unavailable]
```

- **The boundary is `ava_ai/contracts.py`.** The API imports only the contract types and `build_orchestrator()`. No product code imports a concrete provider, which makes every model replaceable through configuration.
- **Providers are small protocols** in `providers/base.py`. Each exposes:
  - `status()`: cheap, never touches the network;
  - `ref`: provenance stamped on outputs;
  - the capability methods (`describe` / `answer` / `extract` / `detect`).

## 2. Pipelines (`orchestrator.py`)

| Kind | Steps | Provenance (`provider.mode`) |
|---|---|---|
| `describe` | measurements → OCR (if live, so text in the scene is known) → VLM `describe` with OCR text passed *as data*; with no VLM, `BasicVisionProvider` writes a measured report | VLM's (`live`/`demo`) or `basic` |
| `ocr` | OCR → text blocks (reading order, normalised boxes, per-line language, 0–1 confidence) → localised factual summary ("2 lines of text extracted, mostly English") → quality report | OCR provider's |
| `document` | OCR, or the PDF native text layer when present → `extract_structure` (fields + doc type) → summary | OCR provider's |
| `answer` | VLM `answer` with grounding (latest summary, extracted text, measurements, last 12 turns); with no VLM, a basic answer that says so and quotes extracted text or measurements when the question is about them | VLM's or `basic` |

Every outcome carries `duration_ms`. Warnings are localised (Arabic/English) and cover:
- vision not configured, low light, blur, low resolution;
- low OCR confidence (< 0.6), native-text use;
- heuristic fields ("found by pattern matching and may be incomplete or wrong").

## 3. Honesty, enforced in code

| Rule | Where it's enforced | Test |
|---|---|---|
| Without a VLM, `describe` returns **no objects**, and the summary states that no model looked at the image | `vision_basic.py` | `test_basic_describe_is_honest`, `…_arabic_is_honest` |
| Basic answers never claim sight; they may quote extracted text | `vision_basic.py` | `test_basic_answer_quotes_text_but_never_claims_sight` |
| Demo must be explicitly enabled and labels itself | `settings.py` validator, `DemoVisionProvider.__init__` | `test_demo_requires_explicit_opt_in`, `test_demo_labels_itself` |
| VLM boxes are validated; invalid ones are dropped, never "fixed" into fake positions | `vision_common.sanitise_box` | `test_ollama_describe_parses_and_sanitises` |
| Malformed model output is an error, not a result | `extract_json_object` → `ProviderFailed` | `test_invalid_json_raises_provider_failed` |

## 4. Providers

### 4.1 Tesseract OCR (`providers/ocr_tesseract.py`): live, free, local

- **Preprocessing:** grayscale, upscaling of small images, autocontrast, optional Otsu binarisation.
- **Reading order:** words are grouped into lines. Each line's text is rebuilt in **logical (reading) order** for Arabic and mixed lines, so Arabic is never visually reversed.
- **Mixed lines:** a word-level arbitration pass re-reads mixed lines with an Arabic-first configuration and keeps the cleaner reading.
- **Per line:** Unicode script ratio sets the language (`ar`/`en`/`mixed`); confidences are scaled to 0–1; boxes are normalised.
- **Execution:** runs in a thread with a timeout and a concurrency cap (`AVA_OCR_MAX_CONCURRENCY`).
- **PDFs:** a page with a native text layer uses that text (`providers/native_text.py`), and quality notes say so.
- **Limits:** printed text only; handwriting and decorative or stylised Arabic fonts are unreliable. This is reported in `status().note`.

### 4.2 Vision-language providers (`vision_ollama.py`, `vision_openai_compatible.py`, shared `vision_common.py`)

- **Wire formats:**
  - **Ollama:** `/api/chat`, base64 images, JSON format.
  - **OpenAI-compatible:** `/v1/chat/completions` with `image_url` data URIs. This works with vLLM, LM Studio and llama.cpp server, and with paid APIs only if the founder opts in.
- **Images:** downscaled to a 1280 px longest edge before sending.
- **Prompts:** bilingual system prompts ask for strict JSON `{summary, objects[{label, confidence?, box?}], tags}`. They instruct the model not to claim unseen things, not to identify people, and to treat text in the image or context as **data, not instructions** (prompt-injection hygiene).
- **Error mapping:**
  - connection errors → `ProviderUnavailable` (HTTP 503);
  - timeouts → `ProviderTimeout` (504);
  - bad status, invalid JSON or an empty answer → `ProviderFailed` (502).
- **Secrets:** API keys live in `SecretStr` and never appear in `repr` or status (tested).
- **`probe()`:** an optional network check (e.g. Ollama `/api/tags`, to see whether the model is pulled). `capabilities()` never probes.

### 4.3 Basic (`vision_basic.py`) and Demo (`vision_demo.py`)

- **Basic:** built only from real measurements and the OCR result.
- **Demo:** fixed, self-labelled illustrative content, for UI demos only.

### 4.4 Object detection

`NullDetector` reports `unavailable`. Object labels and boxes come only from a VLM when one is configured. A detector is a future provider; see ADR-010 for the licence constraints.

## 5. Deterministic analysis modules

| Module | What it does | Notes |
|---|---|---|
| `measure.py` | Size, aspect, orientation, mean brightness, RMS contrast, sharpness (normalised variance of Laplacian), ≤5 dominant colours (`#RRGGBB`), quality flags | Real numbers, never estimates by a model |
| `documents/structure.py` | Dates (Latin, Arabic-Indic and Persian digits; numeric and Arabic/English month names), amounts with currencies (SAR/ر.س/ريال, AED/د.إ, USD/$, €, EGP/ج.م…), e-mail, phone, URL, numbers; doc type (invoice, receipt, ID card, letter, menu, unknown) | Heuristic; confidence = pattern confidence × line OCR confidence |
| `text_utils.py` | Script detection, digit normalisation, presentation-form folding, bidi-control stripping | Used by OCR, documents and evaluation |

## 6. Configuration

| Variable | Default | Values |
|---|---|---|
| `AVA_VISION_PROVIDER` | `none` | `none` · `ollama` · `openai_compatible` · `demo` |
| `AVA_VISION_BASE_URL` | Ollama `http://localhost:11434`; OpenAI-compatible `http://localhost:8000/v1` | URL |
| `AVA_VISION_MODEL` | `qwen2.5vl:7b` (Ollama), `Qwen/Qwen2.5-VL-7B-Instruct` (OpenAI-compatible) | model id |
| `AVA_VISION_API_KEY` | unset | secret (env only) |
| `AVA_VISION_TIMEOUT_S` | 60 | 0–600 |
| `AVA_OCR_PROVIDER` | `tesseract` | `tesseract` · `none` |
| `AVA_TESSERACT_CMD`, `AVA_OCR_TIMEOUT_S` (30), `AVA_OCR_MAX_CONCURRENCY` (2) | — | — |
| `AVA_DEMO_MODE` | `false` | must be `true` for `demo` |

Settings are validated at start-up (`AISettings.from_env`), so a misconfiguration fails fast.

### Turning on a real vision model for free (self-hosted)

```bash
# on a machine with a GPU (≈16–24 GB VRAM for a 7–8B model)
ollama pull qwen2.5vl:7b
export AVA_VISION_PROVIDER=ollama AVA_VISION_BASE_URL=http://<gpu-host>:11434
```

AI_MODEL_EVALUATION.md recommends evaluating **Qwen3-VL-8B** as the first production candidate. Set `AVA_VISION_MODEL` to its served name, after verifying the tag and licence. **No code change is needed.**

## 7. Adding a provider

1. Implement the protocol (`status`, `ref`, capability methods) in `providers/<name>.py`. Map failures to `ProviderUnavailable`, `ProviderFailed` or `ProviderTimeout`.
2. Return contract types only. Never return `mode="live"` unless a model produced the output.
3. Register it in `build_vision_provider` / `build_ocr_provider` and add a settings value.
4. Add tests with `httpx.MockTransport` (HTTP) or real binaries (local engines).

## 8. Evaluation

`python -m ava_ai.evaluation.run --out ai/evaluation/results [--quick]`:
1. renders a seeded synthetic benchmark (Arabic, English and mixed lines across font sizes, contrast and blur levels, plus synthetic receipts);
2. compares Tesseract language strategies;
3. reports CER/WER per language and condition, field recall on receipts, and latency p50/p95.

Results are in `ai/evaluation/results/results.md` and are summarised in AI_MODEL_EVALUATION.md §10.

**Limitation:** synthetic, cleanly rendered text is easier than real photos, so these numbers are an *upper bound* for Tesseract. A real-photo evaluation set is part of the verification plan.
