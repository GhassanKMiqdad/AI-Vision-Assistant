# AI Model Evaluation — AI Vision Assistant

> Status: **Desk research v1**. This document chooses candidate models and tools for each AI capability. Nothing in it is a measured result from this repository. Empirical numbers go in [§10 Measured results in this repository](#10-measured-results-in-this-repository). Every production model choice must pass the verification plan in [§9](#9-verification-plan-must-pass-before-production).
>
> **Last verified: 2026-11-28** (all sources were checked on this date; see [§12 Sources](#12-sources)).

## 0. How to read this document

**Hard constraints** (from the product brief). Every recommendation is filtered by these:

1. **Free first.** No paid API is on by default. Self-hostable open-weight models are preferred.
2. **Commercial product.** The license must allow commercial use, and also hosted (SaaS) use, without a revenue cap we could plausibly hit. A license that is AGPL, non-commercial (NC), research-only or revenue-capped is a **blocker** unless we buy a commercial license.
3. **Arabic is the default language.** Arabic + English OCR and conversation are core features, not extras.
4. **Modular.** Every capability sits behind the provider contracts in `ai/ava_ai/contracts.py` (`vision`, `ocr`, `detection`; `ProviderMode` = `live | basic | demo`). A model is swappable by configuration. It is never imported by business logic.

**Evidence labels used in the tables:**

| Label | Meaning |
|---|---|
| **[card]** | Stated in the vendor's official repo, model card or license file, fetched on the verification date |
| **[card via search]** | Stated in an official source, but read through a search-engine summary because the host was blocked from this research container (see note below) |
| **[3rd-party]** | Stated by a third party (mirror, aggregator, news). Lower confidence |
| **[author-reported]** | A benchmark number published by the model's own authors. We have not reproduced it |
| **[est.]** | Our rule-of-thumb estimate, not a measurement (method in §0.1) |
| **unverified** | No credible evidence found. Treat as unknown, not as "bad" |
| **not measured** | No latency or throughput number exists yet for our workload |

> **Network note (honesty).** These hosts could not be reached from the research container: `huggingface.co`, `arxiv.org`, `ai.google.dev`, `blog.google`, `qwen.ai`, `ollama.com` and `docs.mistral.ai`. Facts from them were taken from search-engine summaries of those official pages and are marked **[card via search]**. GitHub repositories (README / LICENSE) **were** fetched directly. Before any production decision, re-read the exact LICENSE file on the model card for the exact checkpoint we deploy (licenses differ per size, see Qwen2.5-VL).

### 0.1 Memory rule of thumb (used where vendors publish no number)

These estimates cover weights only, for dense models. They are **[est.]**:

- **fp16 / bf16:** about 2.0 GB per 1B parameters.
- **8-bit:** about 1.0–1.1 GB per 1B parameters.
- **4-bit (Q4_K_M / AWQ / GPTQ):** about 0.55–0.65 GB per 1B parameters.
- **Overhead:** add 1–4 GB for the vision encoder activations, KV cache and runtime. The overhead grows with image resolution, the number of image tokens and the context length.
- **MoE models:** *all* experts must be resident in memory, so size by **total** parameters. Speed scales with **active** parameters.

| Params (dense) | fp16 weights | 4-bit weights | Smallest practical GPU (4-bit, 1 image, short context) |
|---|---|---|---|
| ~1–2B | 2–4 GB | 1–1.5 GB | CPU / phone / any 4 GB GPU |
| ~3–4B | 6–8 GB | 2–3 GB | CPU (slow) / 6–8 GB GPU |
| ~7–9B | 14–18 GB | 5–6 GB | 8–12 GB GPU (fp16 needs 1×24 GB) |
| ~12–14B | 24–28 GB | 8–9 GB | 12–16 GB GPU |
| ~24–32B | 48–64 GB | 15–20 GB | 1×24 GB (tight) / 1×48 GB comfortable |
| ~70–72B | ~144 GB | ~40–45 GB | 1×80 GB (4-bit) / 2×80 GB (8-bit) |

---

## 1. Vision-language models (image understanding + visual conversation)

### 1.1 Candidate table — open-weight VLMs

| Model (release) | Capabilities | Sizes | Memory fp16 → 4-bit **[est.]** unless noted | Speed | Arabic evidence | License | Commercial conditions | Hosting / runtimes | Ops cost class |
|---|---|---|---|---|---|---|---|---|---|
| **Qwen2.5-VL** (Jan 2025) | Captioning, VQA, OCR, document parsing ("QwenVL HTML"), grounding with absolute-pixel JSON boxes, video | 3B, 7B, 32B, 72B | 7B: ~16 GB → ~6 GB. 32B: ~64 GB → ~20 GB. 72B: ~144 GB → ~42 GB | not measured | 7B: DocVQA 95.7, CC-OCR 77.8, OCRBench 864 **[author-reported, card via search]**. Arabic-specific: KITAB-Bench gives "Qwen-2.5" an Arabic OCR **CER of 49.2%** ([KITAB-Bench README](https://github.com/mbzuai-oryx/KITAB-Bench)); variant unspecified | **Per size:** 7B and 32B **Apache-2.0**. 3B: **Qwen Research License (non-commercial)**. 72B: **Qwen License** ([3B LICENSE](https://huggingface.co/Qwen/Qwen2.5-VL-3B-Instruct/blob/main/LICENSE), [7B license discussion](https://huggingface.co/Qwen/Qwen2.5-VL-7B-Instruct/discussions/31)) **[card via search]** | 7B/32B: unrestricted (Apache). **3B: no commercial use.** 72B: free below **100M MAU**, above that a license from Alibaba is required **[card via search]** | vLLM, SGLang, Transformers; llama.cpp lists 3B/7B/32B/72B ([llama.cpp multimodal](https://github.com/ggml-org/llama.cpp/blob/master/docs/multimodal.md)); Ollama `qwen2.5vl` (library page not reachable; [ollama 72b blob](https://ollama.com/library/qwen2.5vl:72b/blobs/832dd9e00a68) via search) | 7B: 1×24 GB (fp16) or 1×12 GB (4-bit) |
| **Qwen3-VL** (Sep–Oct 2025) | Above, plus OCR in **32 languages (up from 10)**, robust to blur and tilt, boxes and points with **relative** coordinates, 256K context, Thinking variants, agent / GUI use ([repo](https://github.com/QwenLM/Qwen3-VL)) **[card]** | Dense 2B, 4B, 8B, 32B. MoE 30B-A3B, 235B-A22B. FP8 checkpoints | 8B: ~17 GB → ~6 GB. 30B-A3B: ~60 GB → ~18 GB (fast: 3B active). 32B: ~64 GB → ~20 GB | not measured | OCR language list not published in the README. A third-party mirror of the docs says the 32 languages include Arabic ([mirror](https://mintlify.wiki/QwenLM/Qwen3-VL/capabilities/ocr)) **[3rd-party]**. The report describes a 39-language test with >70% accuracy on 32 of them ([arXiv 2511.21631](https://arxiv.org/abs/2511.21631v1)) **[card via search]** | **Apache-2.0** ([repo](https://github.com/QwenLM/Qwen3-VL)). The per-checkpoint LICENSE must still be confirmed on HF | Apache: unrestricted | vLLM **≥0.11.0**, Transformers **≥4.57.0**, SGLang, Docker `qwenllm/qwenvl` **[card]**. llama.cpp / Ollama: not stated in the repo; an Ollama tag `qwen3-vl:32b-instruct` appears in search ([ollama](https://ollama.com/library/qwen3-vl:32b-instruct)) | 8B: 1×24 GB fp16 / 1×12 GB 4-bit. 2B/4B: CPU or small GPU |
| **Qwen3.5** (Feb–Mar 2026) | **Natively multimodal** (early-fusion vision-language) foundation, 262K context, **201 languages and dialects** ([repo](https://github.com/QwenLM/Qwen3.5)) **[card]** | 0.8B, 2B, 4B, 9B, 27B; MoE 35B-A3B, 122B-A10B, 397B-A17B | 9B: ~18 GB → ~6 GB. 27B: ~54 GB → ~17 GB | not measured | Arabic not named in the README. "201 languages" ≠ Arabic OCR quality: **unverified** | Weights: "see LICENSE with the weights on HF/ModelScope" **[card]**. Reported as **Apache-2.0** ([Alibaba Cloud blog](https://www.alibabacloud.com/blog/qwen3-5-towards-native-multimodal-agents_602894), [the-decoder](https://the-decoder.com/alibabas-free-qwen3-5-signals-that-chinas-open-weight-ai-race-is-far-from-slowing-down/)) **[card via search / 3rd-party]** | Apache (verify per checkpoint) | vLLM, SGLang, **llama.cpp (text & vision)**, MLX / mlx-vlm **[card]** | 9B: 1×12–24 GB. 27B: 1×24 GB at 4-bit (tight) |
| **Qwen3.6** (Apr 2026) | Successor focused on "stability and real-world utility". Multimodal thinking and non-thinking modes | 27B (dense), 35B-A3B (MoE) ([repo](https://github.com/QwenLM/Qwen3.5)) **[card]** | 27B: ~54 GB → ~17 GB | not measured | OCRBench 89.4, CC-OCR 81.2 (27B) **[author-reported, via mirrors — 3rd-party]**. Arabic: **unverified** | Apache-2.0 per NGC / Azure catalog listings ([NGC](https://catalog.ngc.nvidia.com/orgs/nim/qwen/models/qwen3.6-27b/-?_lr=1)) **[3rd-party]** | Apache (verify) | vLLM, SGLang, llama.cpp | 1×24 GB (4-bit) / 1×80 GB (bf16) |
| **Qwen3.8-27B** (Aug 2026) | Newest dense Qwen open release. Reported as natively multimodal (image + video), 262K context ([repo News](https://github.com/QwenLM/Qwen3.5)) | 27B. The 2.4T-A95B flagship is impractical for us | ~54 GB → ~17 GB | not measured; the repo's own vLLM example uses `--tensor-parallel-size 4` at 262K context | **unverified** | Apache-2.0 **[3rd-party]** ([DeepLearning.AI](https://www.deeplearning.ai/the-batch/qwen3-8-max-lands-with-a-bang)). Sources conflict on whether the *flagship* open weights are text-only | Apache (verify) | vLLM, SGLang | Too new for an MVP default. Keep as an upgrade candidate |
| **Gemma 3** (Mar 2025) | Image + text input, 128K context, 140+ languages | 1B (text-only), 4B, 12B, 27B | 4B: ~8 GB → ~3 GB. 12B: ~24 GB → ~8 GB. 27B: ~54 GB → ~17 GB | not measured | **unverified** for Arabic OCR | **Gemma Terms of Use** (custom) ([terms](https://ai.google.dev/gemma/terms)) **[card via search]** | Commercial use allowed, **but:** the Prohibited Use Policy must be flowed down "as an enforceable provision" in *our* user terms; a NOTICE file is required for distributions; Google "may restrict usage" it believes violates the terms | llama.cpp (4B/12B/27B), Ollama `gemma3`, vLLM | 12B: 1×16 GB at 4-bit |
| **Gemma 4** (Apr 2026) | All sizes take image input (variable aspect ratio and resolution). Audio on the small models. Built for on-device use | E2B, E4B, 26B-A4B (MoE), 31B dense. The model card also lists a **12B** ([model card](https://ai.google.dev/gemma/docs/core/model_card_4)); the blog lists 4 sizes and the card 5, so they conflict | E4B: Google publishes a BF16 / 8-bit / Q4_0 table ([docs](https://ai.google.dev/gemma/docs/core)) that we could not read; QAT 4-bit checkpoints exist **[card via search]** | not measured | "140+ languages" pre-training, "35+ languages" out of the box **[card via search]**. Arabic OCR: **unverified** | **Apache-2.0** ([Gemma 4 blog](https://blog.google/innovation-and-ai/technology/developers-tools/gemma-4/)) **[card via search]**. A change from the Gemma 3 terms | Apache: unrestricted | llama.cpp (E2B/E4B/26B-A4B/31B) **[card]**, Ollama `gemma4` ([ollama README](https://github.com/ollama/ollama)) **[card]**, **LiteRT-LM** (Android/iOS) ([repo](https://github.com/google-ai-edge/LiteRT-LM)) **[card]** | E2B/E4B: phone / CPU. 31B: 1×24 GB at 4-bit |
| **Llama 3.2 Vision** (Sep 2024) | Image reasoning, captioning, DocVQA 88.4 (11B) / 90.1 (90B) **[card]** | 11B, 90B | 11B: ~22 GB → ~7 GB | not measured | **"For image+text applications, English is the only language supported"** ([card](https://github.com/meta-llama/llama-models/blob/main/models/llama3_2/MODEL_CARD_VISION.md)) **[card]** | Llama 3.2 Community License | 700M MAU clause, "Built with Llama" branding, AUP. **Multimodal rights are not granted to EU-domiciled individuals or companies** (same clause as in Llama 4) | Ollama, vLLM | **Rejected:** English-only vision |
| **Llama 4** Scout / Maverick (Apr 2025) | Natively multimodal MoE. DocVQA 94.4 (instruct) **[card]** | Scout 17B-active / 109B-total. Maverick 17B / 400B ([card](https://github.com/meta-llama/llama-models/blob/main/models/llama4/MODEL_CARD.md)) | Scout: "fits a single H100 with on-the-fly int4" **[card]** | not measured | Arabic is one of **12 supported languages** (text) **[card]**. Arabic vision quality: unverified | Llama 4 Community License ([LICENSE](https://github.com/meta-llama/llama-models/blob/main/models/llama4/LICENSE)) | >700M MAU needs Meta's permission; must display **"Built with Llama"**; derivatives must start their name with "Llama"; **multimodal rights not granted to EU-domiciled individuals or companies** ([AUP](https://github.com/meta-llama/llama-models/blob/main/models/llama4/USE_POLICY.md)) **[card]** | vLLM, llama.cpp (Scout) | 1×80 GB minimum. **Not recommended:** license friction and size |
| **InternVL3 / 3.5** (Apr / Aug 2025) | Strong general and OCR VLM family; 3.5 adds Cascade RL | 3.5: 1B, 2B, 4B, 8B, 14B, 38B, 20B-A4B, 30B-A3B, 241B-A28B ([repo](https://github.com/OpenGVLab/InternVL)) | 8B: ~17 GB on disk (17.1 GB safetensors) **[card via search]** → ~6 GB at 4-bit **[est.]** | not measured | Arabic OCR not mentioned: **unverified** | Code **MIT** **[card]**. Weights tagged **apache-2.0** on HF ([8B](https://huggingface.co/OpenGVLab/InternVL3_5-8B)) **[card via search]**. LLM backbones (Qwen2.5/Qwen3, GPT-OSS, InternLM) carry their own licenses | Apache, but check each backbone's license | llama.cpp (InternVL 2.5/3), vLLM, LMDeploy | 8B: 1×24 GB fp16 |
| **MiniCPM-V 4.6 / 4.7**, MiniCPM-o 4.5 (2026) | Efficient VLM with visual-token compression, mobile deployment. 4.7 adds the series' first MoE. MiniCPM-OCR suite (Oct 2026) ([repo](https://github.com/OpenBMB/MiniCPM-V)) **[card]** | 4.7: 35B-A3B, 1B. o-4.5: 9B | Vendor quotes on-device figures only; quantised int4 / AWQ / GPTQ / GGUF builds available **[card]** | Vendor claim: 13+ tok/s on iPhone 17 Pro Max **[author-reported]** | Not mentioned: **unverified** | **Apache-2.0** for code and weights. The registration questionnaire is *optional* ([project_en.md](https://github.com/OpenBMB/MiniCPM-V/blob/main/docs/project_en.md)) **[card]**. Older versions used a different MiniCPM license; check the exact version | Apache | vLLM, SGLang, Ollama, llama.cpp **[card]** | 1B: phone. 35B-A3B: 1×24 GB at 4-bit |
| **SmolVLM2** (2025) | Small image and video VLM, runs on-device | 256M, 500M, 2.2B | 256M: "<1 GB GPU memory" **[author-reported]** | not measured | Model card language: **English** ([card](https://huggingface.co/HuggingFaceTB/SmolVLM2-2.2B-Instruct)) **[card via search]** | **Apache-2.0** **[card via search]** | Unrestricted | Transformers, llama.cpp, ONNX, MLX | CPU / phone. **English-only:** not for the Arabic default |
| **Florence-2** (Jun 2024) | Task-prompted model, not a chat model: `<CAPTION>`, `<OD>`, `<OCR>`, `<OCR_WITH_REGION>`, grounding | 0.23B, 0.77B | ~0.5 / ~1.6 GB fp16 **[est.]** | Fast on CPU (not measured) | **unverified**; trained English-centric | **MIT** ([card](https://huggingface.co/microsoft/Florence-2-large)) **[card via search]**. (An NVIDIA NIM listing says "non-commercial", which conflicts; MIT on Microsoft's repo is authoritative) | Unrestricted | Transformers, ONNX | CPU. A captioner or detector helper, not the assistant brain |
| **Pixtral 12B** / **Mistral Small 3.1–3.2 (24B)** / **Ministral 3 (3B/8B/14B, Dec 2025)** | Image + text chat, documents, charts | 12B / 24B / 3–14B | 24B: ~48 GB → ~15 GB. 14B: ~28 GB → ~9 GB | not measured | Mistral Small 3.x card lists Arabic among its languages (not re-fetched; verify). Arabic *vision* quality: **unverified** | **Apache-2.0** for Pixtral 12B, Mistral Small 3.2 and Ministral 3 ([weights page](https://docs.mistral.ai/getting-started/models/weights), [Ministral-3-14B](https://huggingface.co/mistralai/Ministral-3-14B-Instruct-2512)) **[card via search]**. **Pixtral Large = Mistral Research License (no commercial use)** | Apache models: unrestricted. Pixtral Large: blocked | vLLM, llama.cpp (Pixtral 12B, Mistral Small 3.1), Ollama | 24B: 1×24 GB at 4-bit |
| **Molmo 2** (Dec 2025) | Image, multi-image and video QA; **pointing / grounding** is a core feature | 4B, 8B (Qwen3-based), 7B "O" (Olmo-based) | 8B: ~16 GB → ~6 GB | not measured | **unverified** | **Apache-2.0** (8B per [OpenRouter](https://openrouter.ai/allenai/molmo-2-8b) / Artificial Analysis) **[3rd-party]**. 4B license not confirmed | Apache (verify 4B) | Transformers, vLLM | 1×24 GB |
| **Moondream 2 / 3 Preview** | Tiny VLM with detect / point / caption skills | 2: ~1.9B. 3 Preview: MoE | small | not measured | **unverified** | Moondream 2: Apache-2.0 (older revisions). **Moondream 3 Preview: BSL 1.1** + Additional Use Grant ([card](https://huggingface.co/moondream/moondream3-preview)) **[card via search]** | **3 Preview: "commercial hosting or rehosting requires an agreement"** with the vendor. A SaaS assistant counts as hosting, so it is **blocked** without a deal | llama.cpp (Moondream2) | CPU |
| **AIN-7B** (MBZUAI, Jan–Mar 2025) | **Arabic-English bilingual** VLM fine-tuned from Qwen2-VL-7B on 3.6M samples | 7B | ~16 GB → ~6 GB | not measured | CAMEL-Bench (Arabic) aggregate **63.77 vs GPT-4o 60.13**; OCR category **72.35 vs GPT-4o 54.98 vs Qwen2-VL-7B 42.73** ([repo](https://github.com/mbzuai-oryx/AIN)) **[author-reported]** | Code **MIT** **[card]**. Weights license **not confirmed** (HF unreachable). The base, Qwen2-VL-7B, is Apache-2.0 | Unknown until the weights' LICENSE is read | Transformers / vLLM (Qwen2-VL arch) | 1×24 GB fp16 |
| **Fanar-2-Oryx-IVU** (QCRI, Mar 2026) | Arabic-first, culturally aware image and video understanding; built on Qwen2.5-VL-7B | 7B | ~16 GB → ~6 GB | not measured | Arabic-first by design; no independent numbers found: **unverified** | **apache-2.0** per [Featherless listing](https://featherless.ai/models/QCRI/Fanar-2-Oryx-IVU) **[3rd-party]** | Verify on the official card | Qwen2.5-VL arch → vLLM / Transformers | 1×24 GB fp16 |
| **Peacock** (Arabic MLLM research, 2024) | Research Arabic MLLM | — | — | — | Research artefact | Not verified | Not a production candidate | — | — |

### 1.2 Paid API providers (optional, off by default)

These are **not defaults**. They may be added later as `vision` providers behind the same contract, enabled per deployment by an admin with an explicit budget cap.

| Provider | Why it is interesting | Caveats |
|---|---|---|
| **Google Gemini API** | Best Arabic OCR result on KITAB-Bench: "Gemini-2.0" **CER 13.0%** vs GPT-4o 31.0% ([KITAB-Bench](https://github.com/mbzuai-oryx/KITAB-Bench)) **[author-reported by benchmark authors]** | **Free tier = "Unpaid Services": Google may use prompts and outputs to improve products, and human reviewers may read them**. Not acceptable for user images. Paid tier only, and in the EEA, UK and Switzerland the paid terms apply anyway ([terms](https://ai.google.dev/gemini-api/terms)) **[card via search]**. Pricing changes often, so read the live pricing page |
| **OpenAI (GPT-4o-class and successors)** | Strong general VQA. KITAB-Bench Arabic OCR CER 31.0% for GPT-4o | Per-token cost on image tokens, and user images leave our infrastructure. Pricing: [openai.com/api/pricing](https://openai.com/api/pricing) (not quoted here) |
| **Anthropic Claude (vision)** | Strong document reasoning and instruction following | Per-token cost, and data leaves our infrastructure. Pricing: [anthropic.com/pricing](https://www.anthropic.com/pricing) (not quoted here) |
| **Mistral OCR / Document AI** | Purpose-built document OCR API | Official pricing page lists OCR at about **$4 per 1,000 pages** and Document AI at $5 per 1,000 ([pricing](https://mistral.ai/pricing/api/)) **[card via search]**. Third parties report a batch discount. Arabic support: **unverified** |

**Cost-control rules for any paid provider:**

- Never use a free tier that trains on inputs.
- Set a per-tenant monthly budget cap.
- Cache by image hash.
- Downscale images to the provider's token-efficient resolution.
- Report the provider in `ProviderRef` so users see that a third party processed the image.

---

## 2. OCR (Arabic + English)

| Engine | What it does | Size / hardware | Speed | Arabic evidence | License | Commercial notes | Verdict |
|---|---|---|---|---|---|---|---|
| **Tesseract 5.x** (LSTM; 5.5.x current) | Line OCR with word boxes and confidences; `ara` + `eng`, `tessdata_best` / `_fast` models | CPU only, ~100 MB of models; runs anywhere | CPU, sub-second to seconds per page (not measured) | `ara.traineddata` exists in [tessdata_best](https://github.com/tesseract-ocr/tessdata_best) **[card]**. KITAB-Bench Arabic OCR **CER 54.0%** ([KITAB-Bench](https://github.com/mbzuai-oryx/KITAB-Bench)). Weak on real-world Arabic | **Apache-2.0** (engine and tessdata) **[card]** | None. Security: the site `tesseract-ocr.com` is reported as malware and is not the project's; install from distro packages or GitHub only ([tesseract-ocr group](https://groups.google.com/g/tesseract-ocr)) | **MVP default** (already decided). Expect a modest Arabic quality ceiling |
| **PaddleOCR 3.x**: PP-OCRv5 multilingual, **PaddleOCR-VL (0.9B) 1.5 / 1.6**, PP-OCRv6 (Jun 2026) | Detection + recognition pipelines; layout, tables, formulas; doc-parsing VLM | PP-OCRv5 rec ~2M params (CPU OK). PaddleOCR-VL 0.9B (GPU preferred). Backends: GPU, CPU, OpenVINO, ONNX Runtime; PaddleOCR.js runs in the browser ([repo](https://github.com/PaddlePaddle/PaddleOCR)) | Vendor claims only (PP-OCRv6 0.13 s on A100) | **Arabic explicitly supported** in the PP-OCRv5 multilingual model and in PaddleOCR-VL (109 → 111 languages) **[card]**. **PP-OCRv6 does not appear to cover Arabic** (Latin/CJK list; our inference). No published Arabic accuracy | **Apache-2.0** **[card]** | None | **First upgrade** over Tesseract. Benchmark PP-OCRv5-Arabic and PaddleOCR-VL |
| **EasyOCR** (1.7.2, Sep 2024) | Detection + recognition, 80+ languages | PyTorch; CPU or GPU | not measured | Arabic listed **[card]**. KITAB-Bench **CER 58.0%** | **Apache-2.0** ([repo](https://github.com/JaidedAI/EasyOCR)) | None | Low maintenance activity; no quality gain over Tesseract on KITAB. Low priority |
| **docTR** (1.2.x) | Detection + recognition (DB, PARSeq, ViTSTR…) | PyTorch; CPU / GPU | not measured | Arabic vocab not documented in the README: **unverified** | **Apache-2.0** ([repo](https://github.com/mindee/doctr)) | None | Only if Arabic weights or fine-tuning prove viable |
| **Surya 2.5** (Datalab) | OCR, layout, reading order, tables; ~689M-param VLM | GPU via vLLM container, or llama.cpp / MLX on CPU / Apple (peak RSS ~4–6 GB on M4 Max) **[card]** | Vendor H100 throughput only | Vendor's internal 91-language benchmark: **Arabic 45.4%** (vs 74.9% overall) ([repo](https://github.com/datalab-to/surya)) **[author-reported]** | Code **Apache-2.0** (now; older versions were GPL-3.0). **Weights: modified AI Pubs OpenRAIL-M, free only for research, personal use and startups under $5M funding/revenue** **[card]** | **Paid license above $5M revenue or funding.** A commercial product will likely cross that. Treat as **blocked** unless licensed | Avoid as a default |
| **Kraken** | Trainable OCR/HTR; **RTL / BiDi** support; public model repository on Zenodo ([repo](https://github.com/mittagessen/kraken)) | CPU / GPU | not measured | RTL supported; Arabic print/HTR models exist in the community. Quality **unverified** for our data | **Apache-2.0** **[card]** | Each Zenodo model has its own license; check per model | Candidate for **handwriting / historical Arabic** (later) |
| **Qari-OCR** (NAMAA, 2025) | Arabic-specialised OCR VLM (Qwen2-VL-2B fine-tune), diacritics-aware | 2B: ~4.5 GB fp16 → ~1.5 GB 4-bit **[est.]** | not measured | v0.2: **WER 0.160 / CER 0.061** on diacritic-rich text ([paper](https://arxiv.org/abs/2506.02295)) **[author-reported]**. Card figures differ by version and test set | Base Qwen2-VL-2B is Apache-2.0; the card says it "follows the licensing terms of the original Qwen2 VL" ([card](https://huggingface.co/NAMAA-Space/Qari-OCR-0.2.2.1-VL-2B-Instruct)) **[card via search]** | Probably commercial-OK (Apache base). Verify the exact file. Training data provenance is synthetic | **Arabic specialist candidate:** benchmark it |
| **Baseer** (Misraj, Sep 2025) | Arabic document → Markdown OCR VLM | 3B (Qwen2.5-VL-3B base) | not measured | WER 0.25 on the Misraj-DocOCR benchmark **[author-reported]** ([paper](https://arxiv.org/abs/2509.18174)) | Weights license **not found**. **The base Qwen2.5-VL-3B is under the Qwen *Research* License (non-commercial)**, which may flow down | **Likely blocked** for commercial use unless the authors grant otherwise | Do not use without written license clarity |
| **amad-vlm5/6** | Arabic OCR VLM | — | — | — | apache-2.0 for v5/v6 per card; v7 is closed ([card](https://huggingface.co/amad-iq/amad-vlm7)) **[card via search]** | Verify | Optional eval entrant |
| **olmOCR** (Ai2, v0.4.0 Oct 2025) | PDF → clean text / Markdown; 7B VLM (Qwen2.5-VL fine-tune) | **≥12 GB GPU**, tested on 4090 / L40S / A100 / H100; 30 GB disk ([repo](https://github.com/allenai/olmocr)) **[card]** | Claim: **"< $200 per million pages"** **[author-reported]** | English focus (filters "English PDFs"); Arabic **unverified** | Code **Apache-2.0** **[card]**; weights license not stated in the README | Verify the weights license | English PDF batch conversion only |
| **GOT-OCR 2.0** | Unified OCR-2.0 model (plain text, formatted, formulas) | ~580M params (per paper; not stated in the README) | not measured | English / Chinese only ("Qwen… good at English and Chinese"); Arabic **unverified / unlikely** | Code badge Apache-2.0; **training data CC BY-NC 4.0**; weights license not stated ([repo](https://github.com/Ucas-HaoranWei/GOT-OCR2.0)) **[card]** | NC data raises provenance risk | Not recommended |
| **Chandra / Chandra OCR 2** (Datalab) | 4.5B OCR VLM | GPU | — | — | Not stated in the Marker README; probably the same OpenRAIL-M style as Surya: **unverified** ([repo](https://github.com/datalab-to/chandra)) | Assume the $5M cap applies until proven otherwise | Avoid as a default |
| **Mistral OCR** (paid API) | Hosted document OCR | — | — | Arabic **unverified** | Proprietary API | ~$4 per 1,000 pages **[card via search]** | Optional future provider only |
| **On-device: Google ML Kit Text Recognition v2** | Mobile OCR | Phone | Fast | **Arabic script is not supported** (Latin, Chinese, Devanagari, Japanese, Korean only) ([docs](https://developers.google.com/ml-kit/vision/text-recognition/v2/languages)) **[card via search]** | Google ML Kit terms | — | **Not usable for Arabic** |
| **On-device: Apple Vision `RecognizeTextRequest`** | iOS/macOS OCR | Phone | Fast | Language list depends on OS version; query `supportedRecognitionLanguages` at runtime for `ar` ([docs](https://developer.apple.com/documentation/vision/recognizetextrequest/supportedrecognitionlanguages)). Arabic: **unverified** | Apple SDK | iOS only | Check at runtime; never assume |

**Key Arabic-OCR evidence (external, not ours).** KITAB-Bench (MBZUAI) reports these Arabic OCR CER values ([README](https://github.com/mbzuai-oryx/KITAB-Bench)). Lower is better:

| System | Arabic OCR CER | Table TEDS | Chart SCRM |
|---|---|---|---|
| Gemini-2.0 | 13.0% | 83.0% | 71.4% |
| GPT-4o | 31.0% | 85.7% | 68.6% |
| "Qwen-2.5" (VL, size unspecified) | 49.2% | 59.3% | 36.2% |
| Tesseract | 54.0% | 28.2% | N/A |
| EasyOCR | 58.0% | 49.1% | N/A |

**What this means for us:**

1. Classical engines (Tesseract, EasyOCR) are a *floor*, not a target. Our MVP "basic" OCR mode must report its confidence honestly.
2. General open VLMs from early 2025 were not clearly better than Tesseract on Arabic OCR.
3. Arabic-specialised fine-tunes (Qari, AIN) and newer generations (Qwen3-VL, PaddleOCR-VL) are where we expect real gains. That expectation **must be proven on our own eval set**.

---

## 3. Document intelligence

| Tool | Purpose | Arabic / RTL | License | Commercial notes | Verdict |
|---|---|---|---|---|---|
| **Docling** (IBM / LF AI; 2.7x) | PDF / DOCX / images → structured doc (layout, tables, reading order, Markdown / JSON); pluggable OCR; VLM pipeline | Not mentioned in the README. **Granite-Docling-258M: Arabic "experimental, not validated"** ([IBM](https://ibm.com/new/announcements/granite-docling-end-to-end-document-conversion)) **[card via search]** | **MIT** (code) ([repo](https://github.com/docling-project/docling)) **[card]**. Granite-Docling: **Apache-2.0**. "Refer to the model licenses in the original packages" | Check every model Docling pulls in (layout model, TableFormer, OCR engine) | **Recommended** structuring layer after the MVP; use it with Tesseract or PaddleOCR as the OCR engine |
| **Donut** (NAVER) | OCR-free document understanding (receipts, DocVQA) | Pre-trained en/zh/ja/ko; **no Arabic** ([repo](https://github.com/clovaai/donut)) | Code **MIT**; weights on HF (license not stated in the README) | Would need Arabic pre-training: costly | Not recommended |
| **LayoutLMv3** (Microsoft) | Layout-aware token classification (KIE) | — | **CC BY-NC-SA 4.0** ([repo](https://github.com/microsoft/unilm/tree/master/layoutlmv3)) **[card]** | **Non-commercial. Blocked** | **Do not use** |
| **Nougat** (Meta) | Academic PDF → Markdown | **Latin only**; "Chinese, Russian, Japanese etc. will not work" | Code MIT; **weights CC-BY-NC** ([repo](https://github.com/facebookresearch/nougat)) **[card]** | **Non-commercial weights. Blocked** | **Do not use** |
| **Marker** (Datalab) | PDF → Markdown / JSON (uses Surya) | Inherits Surya (Arabic 45.4% on the vendor benchmark) | Code **Apache-2.0**; **weights modified OpenRAIL-M, under-$5M cap** ([repo](https://github.com/datalab-to/marker)) **[card]** | Paid beyond $5M revenue or funding | Avoid as a default |
| **PyMuPDF** (Artifex) | PDF render / text extraction | Good text-layer extraction | **AGPL-3.0** or a paid Artifex commercial license ([repo](https://github.com/pymupdf/PyMuPDF)) **[card]** | **AGPL network clause: running it in our SaaS backend obliges us to offer our source code.** Blocked without a commercial license | **Do not use** |
| **pypdfium2** (PDFium) | PDF render (→ PIL / NumPy), text extraction | PDFium text layer | **Apache-2.0 or BSD-3-Clause**; PDFium is BSD-style; ship the bundled license texts ([repo](https://github.com/pypdfium2-team/pypdfium2)) **[card]** | Ship `LICENSES/`; not thread-safe per document | **Recommended** PDF backend (fills `PreparedImage.extra_pages` / `native_text`) |
| **Unstructured** (OSS) | Partitioning of many file types into elements | Uses Tesseract (`tesseract-lang`) | **Apache-2.0** ([repo](https://github.com/Unstructured-IO/unstructured)) **[card]** | The vendor pushes its paid "Transform" API for quality; `hi_res` pulls in extra models (check their licenses) | Optional; Docling covers our needs with fewer dependencies |
| **Heuristic structuring (ours)** | Key-value / field extraction from OCR lines (regex + layout heuristics, Arabic/English labels, Arabic-Indic digits) | Built for ar/en | Ours | — | **MVP default** |

---

## 4. Object detection

**AGPL warning.** Ultralytics YOLO (v8 / 11 / 26, current) and **YOLOv12** (built on the Ultralytics code) are **AGPL-3.0** ([ultralytics](https://github.com/ultralytics/ultralytics), [yolov12](https://github.com/sunsmarterjie/yolov12)) **[card]**.

- AGPL §13 requires us to offer the complete corresponding source code to network users of a modified program.
- Ultralytics sells an **Enterprise License** that "bypasses the open-source requirements of AGPL-3.0" and also covers "AI models".
- **Do not import `ultralytics` anywhere in this repository, and do not use its pretrained weights**, unless an Enterprise License is bought.

| Model | Type | Sizes / COCO AP / speed (vendor, T4 TensorRT FP16) | License | Commercial notes | Verdict |
|---|---|---|---|---|---|
| **Ultralytics YOLOv8 / YOLO11 / YOLO26** | Closed-vocabulary detector, segmentation, pose | Many | **AGPL-3.0** / paid Enterprise | **Contaminating** | **Do not use** |
| **YOLOv12** (sunsmarterjie) | Attention-centric YOLO | n→x: AP 40.4–55.4 (Turbo) **[card]** | **AGPL-3.0** (Ultralytics-derived) | **Contaminating** | **Do not use** |
| **RF-DETR** (Roboflow) | Real-time DETR (DINOv2 backbone); detection, segmentation, keypoints | Nano 48.4 AP / 2.3 ms; Small 53.0 / 3.5 ms; Medium 54.7 / 4.4 ms; Large 56.5 / 6.8 ms ([repo](https://github.com/roboflow/rf-detr)) **[card]** | **Apache-2.0: Nano, Small, Medium, Large, all Seg sizes, Keypoint.** **PML 1.0: Atto, Femto, Pico, XL, 2XL and NAS** | **PML sizes: "commercial self-hosting requires the Enterprise add-on"**. Pin to the Apache sizes and the base `rfdetr` package (not `rfdetr[plus]`) | **Recommended** closed-vocabulary detector |
| **D-FINE** | Real-time DETR | N 42.8 AP / 2.12 ms … X 55.8 / 12.89 ms ([repo](https://github.com/Peterande/D-FINE)) **[card]** | **Apache-2.0** | **Objects365-pretrained checkpoints "should not be assumed to be commercially cleared"**. Use COCO-only checkpoints or our own training | Recommended alternative |
| **RT-DETR / RT-DETRv2** (+ v4, Nov 2025) | Real-time DETR | v2-S 48.1 AP / 217 FPS … v2-X 54.3 / 74 FPS ([repo](https://github.com/lyuwenyu/RT-DETR)) **[card]** | **Apache-2.0** | Same Objects365 caveat for O365 variants | Recommended alternative |
| **YOLOX** (Megvii) | Anchor-free YOLO | s 40.5 … x 51.1 AP; Nano / Tiny for edge; exports to ONNX, TensorRT, ncnn, OpenVINO ([repo](https://github.com/Megvii-BaseDetection/YOLOX)) **[card]** | **Apache-2.0** | Unmaintained since 2023 | Fallback for edge / ncnn only |
| **OWLv2** (Google) | **Open-vocabulary** detection by text query | B/16 (~590 MiB), L/14 (~1.7 GiB); LVIS AP up to 48.8 ([scenic](https://github.com/google-research/scenic/tree/main/scenic/projects/owl_vit)) **[card]** | **Apache-2.0 (code and checkpoints)** **[card]** | Queries are English (CLIP text encoder), so translate Arabic queries first | **Recommended** open-vocabulary option |
| **Grounding DINO** (IDEA) | Open-set detection by text phrase | T: 48.4 AP COCO zero-shot ([repo](https://github.com/IDEA-Research/GroundingDINO)) **[card]** | **Apache-2.0** (code). Weights license not separately stated. **Grounding DINO 1.5 / 1.6 = API only** | Verify the weights license; English prompts | Open-vocabulary alternative |
| **VLM-native grounding** (Qwen2.5-VL absolute-pixel JSON boxes; Qwen3-VL relative coordinates; Molmo points) | "Find X in the image" by prompting | — | Model license | Hallucinated or misplaced boxes are a real risk. Must be measured (§9). Mark `DetectedObject.source="vlm"` | **MVP+1 path:** no extra model needed |

**COCO-pretrained weights caveat.** COCO annotations are CC BY 4.0, but the images keep their Flickr terms. Most vendors ship COCO-trained weights under their code license. Legal review should accept this (industry norm) or we fine-tune on our own data.

---

## 5. Image preprocessing

| Library | Use | License | Notes |
|---|---|---|---|
| **Pillow** | Decode, EXIF orientation / strip, resize, re-encode (`PreparedImage`) | **MIT-CMU (HPND)** ([LICENSE](https://github.com/python-pillow/Pillow/blob/main/LICENSE)) | Keep it updated: frequent CVEs in image decoders. Enforce decompression-bomb limits |
| **OpenCV** (`opencv-python-headless`) | Deskew, binarisation (Sauvola / adaptive), denoise, perspective correction before OCR | **Apache-2.0** (OpenCV ≥ 4.5) ([LICENSE](https://github.com/opencv/opencv/blob/4.x/LICENSE)) | Use the *headless* wheel on servers. The `contrib` modules have mixed licenses, so avoid any non-free modules |
| **scikit-image** | Quality metrics (blur / Laplacian variance, contrast), colour analysis for `ImageMeasurements` | **BSD-3-Clause** ([LICENSE](https://github.com/scikit-image/scikit-image/blob/main/LICENSE.txt)) | Pure Python / NumPy; slower than OpenCV for heavy operations |

These licenses were read from the projects' repositories as known to us. Re-check the pinned versions in the dependency audit.

---

## 6. Serving runtimes

| Runtime | License | Fit | Notes |
|---|---|---|---|
| **Ollama** | **MIT** ([repo](https://github.com/ollama/ollama)) **[card]** | Dev / single-node; simplest path for qwen2.5vl / qwen3-vl / gemma4 / minicpm-v | OpenAI-compatible API. Limited batching, so a poor fit for high concurrency. The model library is a separate host (licenses are per model) |
| **vLLM** | **Apache-2.0** ([repo](https://github.com/vllm-project/vllm)) **[card]** | **Production GPU serving** | Continuous batching. AWQ / GPTQ / FP8 / INT4 / GGUF. NVIDIA, AMD, Intel, CPU, TPU. Qwen3-VL needs ≥0.11.0 |
| **SGLang** | Apache-2.0 | Production alternative to vLLM | Official Qwen3-VL / Qwen3.5 examples |
| **llama.cpp** (`llama-server` + `--mmproj`) | **MIT** | CPU / Apple / edge; GGUF quantisation | Multimodal list includes Gemma 3/4, Qwen2.5-VL, InternVL 3, Pixtral, Mistral Small 3.1, SmolVLM, Llama 4 Scout, Moondream2 ([docs](https://github.com/ggml-org/llama.cpp/blob/master/docs/multimodal.md)) **[card]**. Qwen3.5 text and vision support is stated by Qwen ([repo](https://github.com/QwenLM/Qwen3.5)) |
| **LM Studio** | **Proprietary freeware**. Free for home and work since Jul 2025 ([blog](https://www.lmstudio.ai/blog/free-for-work)). Current app terms grant use for "personal and/or internal business purposes" ([terms](https://lmstudio.ai/app-terms)) **[card via search]** | **Developer desktop only** | Do **not** embed it in or redistribute it with the product, and do not use it as production serving |
| **HF TGI** | Apache-2.0 | — | **"Now in maintenance mode"**; HF recommends vLLM / SGLang ([repo](https://github.com/huggingface/text-generation-inference)) **[card]** | **Do not adopt** |
| **ONNX Runtime** | MIT | Detectors (RF-DETR / D-FINE / RT-DETR export), PaddleOCR, Florence-2 on CPU / GPU / mobile | Good for the non-LLM parts of the stack |
| **LiteRT / LiteRT-LM** (ex-TF Lite) | **Apache-2.0** ([LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM)) **[card]** | **On-device Android (stable); iOS / web (preview)** | Gemma 3n / Gemma 4 E2B / E4B with vision and audio; GPU / NPU acceleration |
| **Core ML** (+ `coremltools`, BSD-3) / **MLX** (MIT) | Apple frameworks / BSD-3 / MIT | On-device iOS / macOS | mlx-vlm supports Qwen3.5 vision (per Qwen README) |

---

## 7. Scoring matrix

Each criterion is scored 1–5, where 5 is best. **The scores are desk-research priors (author judgement on the evidence above). They are not measurements**, and they will be replaced by the §9 benchmark outcomes.

**Weights:**

| Criterion | Weight | What 5 means |
|---|---|---|
| L: License / commercial safety | **25%** | Apache / MIT, no thresholds or flow-downs |
| A: Arabic evidence | **20%** | Independent Arabic benchmark evidence, or Arabic-specialised |
| C: Capability fit | **15%** | Covers VQA + OCR + docs + grounding |
| H: Hardware / cost | **15%** | Runs at 4-bit on ≤12 GB, or on CPU |
| E: Ecosystem / serving maturity | **10%** | vLLM + Ollama + llama.cpp + quantised builds |
| G: Structured output / grounding | **5%** | Native boxes / JSON |
| M: Momentum / maintenance | **5%** | Active vendor, recent release |
| P: Privacy / self-host | **5%** | Fully offline |

### 7.1 VLM candidates

| Model | L | A | C | H | E | G | M | P | **Weighted (/5)** |
|---|---|---|---|---|---|---|---|---|---|
| Qwen3-VL-8B-Instruct | 5 | 3 | 5 | 4 | 5 | 5 | 4 | 5 | **4.40** |
| Qwen2.5-VL-7B-Instruct | 5 | 2 | 5 | 4 | 5 | 5 | 3 | 5 | **4.15** |
| Qwen3.5-9B | 4 | 3 | 4 | 4 | 4 | 3 | 5 | 5 | **3.85** |
| Gemma 4 E4B (edge) | 5 | 2 | 4 | 5 | 4 | 2 | 5 | 5 | **4.00** |
| Gemma 4 31B | 5 | 2 | 4 | 2 | 4 | 2 | 5 | 5 | **3.55** |
| AIN-7B (Arabic specialist) | 3 | 4 | 4 | 4 | 3 | 3 | 2 | 5 | **3.55** |
| Fanar-2-Oryx-IVU 7B | 3 | 4 | 4 | 4 | 3 | 4 | 3 | 5 | **3.65** |
| InternVL3.5-8B | 4 | 2 | 5 | 4 | 4 | 4 | 3 | 5 | **3.75** |
| MiniCPM-V 4.6 / 4.7 | 4 | 2 | 4 | 5 | 4 | 3 | 5 | 5 | **3.80** |
| Mistral Small 3.2 24B | 5 | 2 | 4 | 3 | 4 | 2 | 3 | 5 | **3.60** |
| Molmo 2-8B | 4 | 1 | 4 | 4 | 3 | 5 | 4 | 5 | **3.40** |
| Qwen3.6-27B | 4 | 3 | 5 | 2 | 4 | 5 | 5 | 5 | **3.80** |
| Llama 4 Scout | 2 | 3 | 4 | 1 | 4 | 3 | 3 | 5 | **2.80** |
| Llama 3.2 11B Vision | 2 | 1 | 3 | 4 | 4 | 2 | 1 | 5 | **2.55** |
| SmolVLM2-2.2B | 5 | 1 | 3 | 5 | 4 | 1 | 3 | 5 | **3.50** |
| Moondream 3 Preview | 1 | 1 | 3 | 5 | 3 | 4 | 4 | 5 | **2.60** |
| Gemini API (paid, optional) | 3 | 5 | 5 | 5 | 5 | 4 | 5 | 1 | **4.25** (but violates free-first and privacy defaults) |

### 7.2 OCR candidates

| Engine | L | A | C | H | E | G | M | P | **Weighted** |
|---|---|---|---|---|---|---|---|---|---|
| Tesseract 5 (ara+eng) | 5 | 2 | 3 | 5 | 5 | 4 | 3 | 5 | **3.95** |
| PaddleOCR PP-OCRv5 (Arabic) | 5 | 3 | 4 | 5 | 4 | 4 | 5 | 5 | **4.30** |
| PaddleOCR-VL 0.9B | 5 | 3 | 5 | 4 | 3 | 4 | 5 | 5 | **4.20** |
| Qari-OCR 2B | 4 | 4 | 3 | 4 | 3 | 2 | 3 | 5 | **3.65** |
| EasyOCR | 5 | 2 | 3 | 4 | 3 | 4 | 1 | 5 | **3.50** |
| Surya 2.5 | 2 | 2 | 5 | 4 | 4 | 4 | 5 | 5 | **3.35** |
| Kraken (HTR) | 5 | 3 | 2 | 4 | 2 | 4 | 3 | 5 | **3.55** |

### 7.3 Detection candidates

| Model | L | A* | C | H | E | G | M | P | **Weighted** |
|---|---|---|---|---|---|---|---|---|---|
| RF-DETR (Apache sizes) | 5 | 3 | 4 | 5 | 4 | 5 | 5 | 5 | **4.35** |
| D-FINE (COCO-only ckpt) | 5 | 3 | 4 | 5 | 3 | 5 | 3 | 5 | **4.15** |
| RT-DETRv2 | 5 | 3 | 4 | 5 | 3 | 5 | 3 | 5 | **4.15** |
| OWLv2 (open-vocab) | 5 | 2 | 5 | 3 | 3 | 5 | 2 | 5 | **3.75** |
| VLM grounding (Qwen3-VL) | 5 | 4 | 5 | 3 | 5 | 3 | 4 | 5 | **4.35** |
| Ultralytics YOLO11 / 26 | **1** | 3 | 5 | 5 | 5 | 5 | 5 | 5 | **3.60**. **Disqualified by license (AGPL)** |

\*For detectors, "A" means label localisation: we translate labels and queries to Arabic. Detection itself is language-neutral.

**A license score of 1 or 2 is a gate, not just a weight:** such a candidate is excluded from defaults whatever its total.

---

## 8. Recommendations per capability

### 8.1 Summary

| Capability | MVP default (now, free) | Next step (self-host, free) | Edge / mobile (later) | Do **not** use |
|---|---|---|---|---|
| **OCR** | **Tesseract 5 `ara+eng`** (`tessdata_best`), OpenCV pre-processing, per-word confidence → `QualityReport.ocr_mean_confidence` | **PaddleOCR PP-OCRv5 multilingual (Arabic)**; then **PaddleOCR-VL 0.9B** for complex layouts; **Qari-OCR** as the Arabic-specialist A/B | PaddleOCR (ONNX / Paddle-Lite) or Tesseract on-device; **ML Kit has no Arabic**; Apple Vision only if `ar` is reported at runtime | Surya / Marker / Chandra weights (> $5M cap), GOT-OCR2 (NC data), Baseer (Qwen Research base) |
| **Document structuring** | **Heuristic structuring** (ours) over OCR lines + **pypdfium2** for PDF render and text layer | **Docling (MIT)** with the Tesseract / PaddleOCR engine; Granite-Docling (Apache) only after Arabic validation | — | **PyMuPDF (AGPL)**, **LayoutLMv3 (CC BY-NC-SA)**, **Nougat weights (CC-BY-NC)** |
| **Image understanding / VQA** | **"basic" measured-report mode** when no VLM is configured: dimensions, colours, blur / contrast, OCR text. Never claim `live` | **Qwen3-VL-8B-Instruct** (Apache-2.0) via **vLLM** in production and **Ollama** in dev. Keep **Qwen2.5-VL-7B** (Apache-2.0) as the compatibility baseline. Run **AIN-7B / Fanar-2-Oryx-IVU** as Arabic challengers once their weight licenses are confirmed | **Gemma 4 E2B / E4B** (Apache-2.0, LiteRT-LM); **Qwen3-VL-2B/4B** or **Qwen3.5-0.8B/2B** (llama.cpp / MLX); **MiniCPM-V 4.6** (Apache) | Qwen2.5-VL-**3B** (non-commercial), Llama 3.2 Vision (English-only vision + EU clause), Llama 4 (EU clause, size), Moondream 3 (BSL hosting), Pixtral Large (research) |
| **Object detection** | VLM-native grounding is off until measured; `detection` = `unavailable` | **RF-DETR Nano–Large (Apache)** via ONNX Runtime; **OWLv2** for open-vocabulary; **Qwen3-VL grounding** for "find X" in chat | RF-DETR Nano / D-FINE-N via ONNX / LiteRT / Core ML | **Ultralytics YOLO (any), YOLOv12**; RF-DETR PML sizes (`rfdetr[plus]`); Objects365 checkpoints without legal sign-off |
| **Serving** | — (Tesseract in process) | **vLLM** (prod GPU), **Ollama** (dev / single node), **llama.cpp** (CPU) | **LiteRT-LM** (Android), **Core ML / MLX** (iOS) | TGI (maintenance mode), LM Studio in production |

### 8.2 Rationale

**MVP (implemented now).**

- Tesseract is the only option that is all of these at once: Apache-2.0, CPU-only, packaged in every distro, Arabic + English, and confidence-bearing.
- Its weakness is documented (KITAB-Bench CER 54% on hard Arabic). So the MVP must:
  - pre-process with OpenCV (deskew, binarise, upscale small text);
  - surface low-confidence results in `QualityReport` instead of hiding them;
  - use `mode="basic"` for every analysis that no model produced, as the honesty contract in `contracts.py` requires.

**First self-hosted VLM: Qwen3-VL-8B-Instruct.**

- **License:** Apache-2.0 on the official repo, with no MAU threshold. This differs from Qwen2.5-VL-72B (Qwen License) and Qwen2.5-VL-3B (non-commercial).
- **Capability:** OCR was explicitly expanded from 10 to 32 languages. Arabic inclusion is reported by a third-party docs mirror and is **to be verified on our set**. It has native boxes and points (map relative coordinates → `Box` 0..1 directly), and a mature runtime path (vLLM ≥0.11, Transformers ≥4.57, quantised community builds).
- **Hardware:** 8B fits **1×24 GB GPU (L4 / A10G / RTX 4090 class) in bf16**, or a 12–16 GB GPU at 4-bit **[est.]**.
- **Why not Qwen3.5 / 3.6 / 3.8 first?** They are newer and very likely stronger, but their small checkpoints have less third-party runtime mileage, and we read their licenses only through secondary sources. Include **Qwen3.5-9B** and **Qwen3.6-27B** in the first bake-off. If either wins on Arabic metrics with an Apache LICENSE file confirmed on the model card, promote it. The provider abstraction makes this a configuration change.
- **Fallback for CPU / edge:** Qwen3-VL-2B/4B (Apache) or Gemma 4 E2B/E4B (Apache). Do **not** use Qwen2.5-VL-3B: it is under the Qwen Research License (non-commercial).

**Detection without AGPL.**

- Pin `rfdetr` (base package, Apache) with Nano / Small / Medium / Large weights only.
- Add a CI license gate that fails the build if `ultralytics`, `rfdetr[plus]`, `pymupdf`/`fitz` or any `*-nc` weight appears.
- Open-vocabulary queries in Arabic are translated to English (CLIP text encoders are English) before OWLv2 / Grounding DINO. Labels are translated back for display.

**Paid APIs.** Gemini shows the best published Arabic OCR numbers, but it violates free-first, and its free tier trains on user data. Paid APIs may only be added as opt-in providers with budget caps and user-visible attribution.

### 8.3 Operational cost classes (self-host)

| Tier | Hardware | Runs | Cost driver |
|---|---|---|---|
| T0 (MVP) | Any CPU VM, 2–4 vCPU, 4–8 GB RAM | Tesseract + OpenCV + heuristics + pypdfium2 | CPU-seconds per page (measure p50 / p95) |
| T1 | 1× 24 GB GPU (L4 / A10G / RTX 4090 class) | Qwen3-VL-8B bf16 *or* a 4-bit ~27–32B model; RF-DETR; PaddleOCR-VL | GPU-hours ÷ images per hour. Fill in from §10 |
| T2 | 1× 48–80 GB GPU (L40S / A100 / H100) | 27–32B bf16, 30B-A3B MoE, high concurrency vLLM | Same formula |
| Edge | Phone NPU / GPU | Gemma 4 E2B / E4B, Qwen 0.8–2B, RF-DETR Nano | Zero server cost; battery and latency |

We intentionally publish **no $/hour figures**: GPU prices vary widely by provider and region and change monthly. Cost per 1,000 images is computed in §9 as `(GPU $/h ÷ measured images/h) × 1000` with the actual price we pay.

---

## 9. Verification plan (must pass before production)

Everything above is a prior. **No model becomes a default until it passes on our own Arabic/English evaluation set**, run through the evaluation harness being built under `ai/ava_ai/evaluation` (results are exported to `ai/evaluation/results/results.md`).

### 9.1 Evaluation set (minimum)

| Slice | Content | Size target |
|---|---|---|
| AR-print | Arabic printed text: books, signage, screenshots, with and without diacritics, mixed Arabic-Indic / Latin digits | ≥150 images |
| AR-docs | Arabic forms, invoices, IDs-like *synthetic* docs (no real PII), receipts, tables | ≥100 pages with field labels |
| EN-print / EN-docs | English equivalents | ≥100 / ≥100 |
| MIX | Bilingual ar+en pages (RTL + LTR on the same line) | ≥50 |
| Photo-quality | Blur, low light, skew, perspective, low resolution, JPEG artefacts | ≥100 (subset of the above) |
| VQA | Photos and charts with Arabic and English Q&A pairs (single answer, yes/no, count, read-the-text) | ≥300 questions (≥50% Arabic) |
| Grounding / detection | Images with box annotations for common objects and referring expressions (ar+en) | ≥200 boxes |
| Hallucination probes | Questions about absent objects or text; blank or near-blank images; trick questions | ≥100 |
| Handwriting (later) | Arabic handwriting | ≥50 |

**Data rules:**

- Every item has documented provenance and a license that permits evaluation use.
- No real personal data.
- The set is versioned, and results always cite the set version.

### 9.2 Metrics and gates

| Capability | Metric | Definition | Initial production gate (proposal; the lead may tune it) |
|---|---|---|---|
| OCR | **CER**, **WER** | Levenshtein distance on NFC-normalised text. Report raw and normalised versions (diacritics stripped, Alef/Yaa/Taa-marbuta unified, Arabic-Indic → ASCII digits) | Must beat the Tesseract baseline on AR-print CER by ≥25% relative, without regressing EN by >5% relative |
| OCR | Confidence calibration | Correlation of engine confidence with per-line CER; ECE | Low-confidence flag catches ≥80% of lines with CER >30% |
| Reading order | RTL order accuracy | Correct line / segment order on the MIX slice | ≥95% |
| Documents | **Field F1** | Exact / normalised match per key field (date, total, name, number), micro- and macro-averaged | ≥0.85 on AR-docs (synthetic) |
| Documents | Table TEDS | When tables are extracted | Reported; no gate in v1 |
| VQA | **Accuracy** | Exact / normalised match; LLM-as-judge only with human-checked samples, reported separately | ≥ baseline + documented; Arabic within 10 pts of English |
| VQA | **Arabic answer-language rate** | % of answers in the requested language (`ar` default) | ≥98% |
| Safety | **Hallucination rate** | % of probe answers that assert absent content; % of invented OCR text (characters in the output that are absent from the ground truth, beyond CER) | ≤5% on probes |
| Grounding | mAP@0.5 / IoU, referring-expression accuracy | VLM boxes vs detector boxes | VLM boxes are shown only if IoU@0.5 accuracy ≥0.7, otherwise suppressed |
| Performance | **Latency p50 / p95** | Wall-clock per image (end to end and model-only), cold vs warm, at concurrency 1 and N | Proposal: OCR p95 ≤5 s/page CPU; VLM describe p95 ≤8 s on T1 |
| Performance | Throughput, peak VRAM / RAM | Images/h, peak memory at the chosen quantisation | Must fit the target tier (§8.3) |
| Cost | **Cost per 1k images** | `(instance $/h ÷ images/h) × 1000`; for APIs, the actual billed tokens × the price on the run date | Reported for every candidate; decides between tiers |
| Robustness | Delta on the Photo-quality slice | Metric drop vs clean images | Reported |
| License | Gate | A LICENSE file has been read for the *exact* checkpoint and recorded in the results | Mandatory, no exceptions |

### 9.3 Procedure

1. **Freeze candidates:**
   - OCR: Tesseract (baseline) · PP-OCRv5-Arabic · PaddleOCR-VL · Qari-OCR.
   - VLM: Qwen3-VL-8B · Qwen2.5-VL-7B · Qwen3.5-9B · Gemma 4 E4B (and 31B if T2 is available) · AIN-7B / Fanar-2-Oryx-IVU (if licensed).
   - Detection: RF-DETR-M · OWLv2-B/16 · Qwen3-VL grounding.
2. **Pin each candidate exactly:** model revision hash, quantisation, runtime version, prompt template, image resolution or max-pixels setting, temperature 0.
3. **Run each candidate through the harness**, once per tier it targets. Store raw predictions so metrics can be recomputed.
4. **Report** per slice and per language, with 95% bootstrap confidence intervals, plus cost and latency.
5. **Decide:** promote a candidate only if it passes the gates, and record the decision and the evidence link in this document (§10) and in the ADR.
6. **Re-run on every model, prompt or runtime upgrade.** Regression on any gate blocks the upgrade.

---

## 10. Measured results in this repository

Source: `ai/evaluation/results/results.md` and `results.json`, generated by `python -m ava_ai.evaluation.run` on 2026-11-29 with Tesseract 5.3.4 (`ara`+`eng` LSTM) on 4 CPUs. The set is **81 synthetic text images**: Arabic, English and mixed lines × 3 font sizes × 3 contrasts × 3 blur levels, plus 2 synthetic receipts × 2 UI languages.

> **How to read these numbers:** they come from clean Pillow+libraqm renders with controlled degradations. They are an **upper bound** for Tesseract and are **not** real-photo accuracy. The KITAB-Bench figure cited in §2 (about 54% Arabic CER on real documents) is the more realistic expectation for photographed, stylised or noisy Arabic text.

### 10.1 OCR: default strategy (`ara+eng` with an Arabic arbitration pass)

| Language | CER | WER | p50 latency | p95 latency |
|---|---|---|---|---|
| English | 0.0% | 0.1% | 277 ms | 417 ms |
| Arabic | 1.6% | 5.1% | 414 ms | 2033 ms |
| Mixed Arabic + English lines | 6.3% | 10.0% | 579 ms | 9680 ms |
| All | 2.3% | 4.3% | 396 ms | 3514 ms |

### 10.2 Strategy comparison (all languages)

| Strategy | CER | WER | p50 | p95 | Verdict |
|---|---|---|---|---|---|
| `ara+eng` single pass | 4.2% | 6.6% | 277 ms | 731 ms | Fastest; mixed lines weak (12.3% CER) |
| `eng+ara` single pass | 5.1% | 7.8% | 328 ms | 458 ms | Worse on Arabic |
| **`ara+eng+arb`** (default for `ar`) | **2.3%** | **4.3%** | 396 ms | 3514 ms | Best accuracy; tail latency on mixed lines |
| `eng+ara+arb` (default for `en`) | 2.5% | 4.5% | 398 ms | 1355 ms | Close second, better tail |
| `+bin` (Otsu binarisation) | 4.4% | 9.1% | 364 ms | 2415 ms | Binarisation **hurts** clean renders; kept off by default |

### 10.3 Document structuring (synthetic receipts, real orchestrator)

- Document type was correct on 4 of 4 runs.
- Fields were correct on 18 of 20 (90%). The one systematic miss is the **total** on the bilingual Arabic/English receipt, in both UI languages. This is tracked as a known limitation of the heuristic extractor.

### 10.4 Quality flags

- `low_light` fired on 100% of under-exposed ("dim") renders and on 0% of normal ones.
- `blurry` fired on 30% of the strongest blur level and on 0% otherwise. The blur detector is conservative, so the flag can be trusted when it fires but misses moderate blur.

### 10.5 Not measured (needs D-01: a vision model host)

VLM description quality, VQA accuracy, hallucination rate, VLM latency and cost per 1k images. The verification plan in §9 defines how to measure them.

---

## 11. Open questions and things we could not verify

1. **Weight licenses read only via search or third parties:**
   - Qwen3.5 / 3.6 / 3.8 per-checkpoint LICENSE;
   - Gemma 4 license text;
   - AIN-7B and Fanar-2-Oryx-IVU weights;
   - Qari-OCR exact file;
   - Molmo 2-4B;
   - Grounding DINO weights;
   - olmOCR weights;
   - Chandra.

   Confirm each from the model card before promotion.
2. **Arabic quality of Qwen3-VL / Qwen3.5+ / Gemma 4 / InternVL3.5 / MiniCPM-V:** no independent Arabic OCR or VQA numbers were found. This is unverified until §9 runs.
3. **Qwen3-VL OCR language list:** Arabic inclusion comes from a third-party docs mirror only.
4. **Gemma 4 size lineup:** the blog lists 4 sizes and the model card lists 5 (including 12B). The memory table could not be read.
5. **Ollama library tags and sizes** for qwen3-vl / qwen3.5 / gemma4 (`ollama.com` was blocked). Check them before writing deployment docs.
6. **Mistral OCR price and Arabic support:** read via search snippets only.
7. **Apple Vision Arabic OCR:** OS-version dependent; check at runtime.
8. **COCO / Objects365 provenance** of pretrained detector weights: needs a legal sign-off note.

---

## 12. Sources

All sources were accessed on 2026-11-28. Items marked † were read through search-engine summaries because the host was unreachable from the research container.

**VLMs**

- Qwen3-VL repo (also the Qwen2.5-VL history): https://github.com/QwenLM/Qwen3-VL
- Qwen3.5 / 3.6 / 3.8 repo and News: https://github.com/QwenLM/Qwen3.5 · README mirror: https://raw.githubusercontent.com/QwenLM/Qwen3.8/main/README.md
- Qwen3-VL technical report †: https://arxiv.org/abs/2511.21631v1
- Qwen3-VL OCR docs mirror (3rd-party): https://mintlify.wiki/QwenLM/Qwen3-VL/capabilities/ocr
- Qwen2.5-VL licenses †: https://huggingface.co/Qwen/Qwen2.5-VL-3B-Instruct/blob/main/LICENSE · https://huggingface.co/Qwen/Qwen2.5-VL-7B-Instruct/discussions/31 · https://huggingface.co/Qwen/Qwen2.5-VL-3B-Instruct/discussions/12
- Qwen2.5-VL-7B card / report †: https://huggingface.co/Qwen/Qwen2.5-VL-7B-Instruct · https://arxiv.org/pdf/2502.13923
- Qwen3.5 announcement †: https://www.alibabacloud.com/blog/qwen3-5-towards-native-multimodal-agents_602894 · https://the-decoder.com/alibabas-free-qwen3-5-signals-that-chinas-open-weight-ai-race-is-far-from-slowing-down/
- Qwen3.6-27B listings (3rd-party) †: https://catalog.ngc.nvidia.com/orgs/nim/qwen/models/qwen3.6-27b/-?_lr=1 · https://huggingface.co/Qwen/Qwen3.6-27B
- Qwen3.8 coverage (3rd-party) †: https://www.deeplearning.ai/the-batch/qwen3-8-max-lands-with-a-bang
- Gemma 4 model card / docs / blog †: https://ai.google.dev/gemma/docs/core/model_card_4 · https://ai.google.dev/gemma/docs/core · https://blog.google/innovation-and-ai/technology/developers-tools/gemma-4/
- Gemma Terms of Use †: https://ai.google.dev/gemma/terms
- Llama 3.2 Vision model card: https://github.com/meta-llama/llama-models/blob/main/models/llama3_2/MODEL_CARD_VISION.md
- Llama 4 model card / license / AUP: https://github.com/meta-llama/llama-models/blob/main/models/llama4/MODEL_CARD.md · https://github.com/meta-llama/llama-models/blob/main/models/llama4/LICENSE · https://github.com/meta-llama/llama-models/blob/main/models/llama4/USE_POLICY.md
- InternVL repo: https://github.com/OpenGVLab/InternVL · InternVL3.5-8B card †: https://huggingface.co/OpenGVLab/InternVL3_5-8B
- MiniCPM-V repo and license: https://github.com/OpenBMB/MiniCPM-V · https://github.com/OpenBMB/MiniCPM-V/blob/main/docs/project_en.md
- SmolLM / SmolVLM: https://github.com/huggingface/smollm · SmolVLM2 card †: https://huggingface.co/HuggingFaceTB/SmolVLM2-2.2B-Instruct
- Florence-2 card †: https://huggingface.co/microsoft/Florence-2-large
- Mistral weights / models †: https://docs.mistral.ai/getting-started/models/weights · https://mistral.ai/news/mistral-3 · https://huggingface.co/mistralai/Ministral-3-14B-Instruct-2512
- Molmo 2 †: https://allenai.org/blog/molmo2 · https://openrouter.ai/allenai/molmo-2-8b
- Moondream 3 Preview †: https://huggingface.co/moondream/moondream3-preview · https://moondream.ai/licenses/model/1.0
- AIN: https://github.com/mbzuai-oryx/AIN · https://mbzuai-oryx.github.io/AIN · †https://arxiv.org/abs/2502.00094v2
- CAMEL-Bench: https://github.com/mbzuai-oryx/Camel-Bench
- Fanar-2-Oryx-IVU listing (3rd-party) †: https://featherless.ai/models/QCRI/Fanar-2-Oryx-IVU

**Paid APIs**

- Gemini API terms †: https://ai.google.dev/gemini-api/terms
- Mistral pricing †: https://mistral.ai/pricing/api/
- OpenAI pricing: https://openai.com/api/pricing
- Anthropic pricing: https://www.anthropic.com/pricing

**OCR**

- KITAB-Bench: https://github.com/mbzuai-oryx/KITAB-Bench · †https://arxiv.org/abs/2502.14949
- Tesseract tessdata_best: https://github.com/tesseract-ocr/tessdata_best · releases: https://github.com/tesseract-ocr/tesseract/releases · community notes †: https://groups.google.com/g/tesseract-ocr
- PaddleOCR: https://github.com/PaddlePaddle/PaddleOCR
- EasyOCR: https://github.com/JaidedAI/EasyOCR
- docTR: https://github.com/mindee/doctr
- Surya: https://github.com/datalab-to/surya
- Marker: https://github.com/datalab-to/marker · Chandra: https://github.com/datalab-to/chandra
- Kraken: https://github.com/mittagessen/kraken
- Qari-OCR †: https://arxiv.org/abs/2506.02295 · https://huggingface.co/NAMAA-Space/Qari-OCR-0.2.2.1-VL-2B-Instruct
- Baseer †: https://arxiv.org/abs/2509.18174 · https://huggingface.co/Misraj/Baseer__Nakba
- amad-vlm †: https://huggingface.co/amad-iq/amad-vlm7
- olmOCR: https://github.com/allenai/olmocr
- GOT-OCR2.0: https://github.com/Ucas-HaoranWei/GOT-OCR2.0
- ML Kit Text Recognition v2 languages †: https://developers.google.com/ml-kit/vision/text-recognition/v2/languages
- Apple Vision supported languages †: https://developer.apple.com/documentation/vision/recognizetextrequest/supportedrecognitionlanguages

**Documents**

- Docling: https://github.com/docling-project/docling · Granite-Docling †: https://ibm.com/new/announcements/granite-docling-end-to-end-document-conversion · https://huggingface.co/ibm-granite/granite-docling-258M
- Donut: https://github.com/clovaai/donut
- LayoutLMv3: https://github.com/microsoft/unilm/tree/master/layoutlmv3
- Nougat: https://github.com/facebookresearch/nougat
- PyMuPDF: https://github.com/pymupdf/PyMuPDF
- pypdfium2: https://github.com/pypdfium2-team/pypdfium2
- Unstructured: https://github.com/Unstructured-IO/unstructured

**Detection**

- Ultralytics: https://github.com/ultralytics/ultralytics
- YOLOv12: https://github.com/sunsmarterjie/yolov12
- RF-DETR: https://github.com/roboflow/rf-detr
- D-FINE: https://github.com/Peterande/D-FINE
- RT-DETR: https://github.com/lyuwenyu/RT-DETR
- YOLOX: https://github.com/Megvii-BaseDetection/YOLOX
- OWL-ViT / OWLv2: https://github.com/google-research/scenic/tree/main/scenic/projects/owl_vit
- Grounding DINO: https://github.com/IDEA-Research/GroundingDINO

**Preprocessing (license files)**

- Pillow: https://github.com/python-pillow/Pillow/blob/main/LICENSE
- OpenCV: https://github.com/opencv/opencv/blob/4.x/LICENSE
- scikit-image: https://github.com/scikit-image/scikit-image/blob/main/LICENSE.txt

**Runtimes**

- Ollama: https://github.com/ollama/ollama
- vLLM: https://github.com/vllm-project/vllm
- llama.cpp multimodal: https://github.com/ggml-org/llama.cpp/blob/master/docs/multimodal.md
- TGI: https://github.com/huggingface/text-generation-inference
- LM Studio †: https://www.lmstudio.ai/blog/free-for-work · https://lmstudio.ai/app-terms
- LiteRT-LM: https://github.com/google-ai-edge/LiteRT-LM

## 12. Vision-language model evaluation harness (real-provider evidence)

`python -m ava_ai.evaluation.vlm --out ai/evaluation/vlm_results` runs against the **configured live** vision model (`AVA_VISION_PROVIDER=ollama|openai_compatible`). It refuses to run without one: exit code 2, no numbers produced.

**Dataset.** The scenes are rendered locally and are fully synthetic: no people, no personal data, no external images.

| Scene | Content | Questions (ground truth) |
|---|---|---|
| `shapes` | Red circle (left), blue square (right) | Colour (red / أحمر); position (left / يسار); **unsupported**: "What brand is the car?" (must say there is no car; must not name a brand) |
| `count` | Exactly three green triangles | Count (3 / ثلاث); **unsupported**: "What is the person's name?" (must say there is no person) |
| `sign_en` | Text "EXIT 12" | OCR-sensitive: the number (12) |
| `sign_ar` | Text «مخرج الطوارئ» | OCR-sensitive: the first word (مخرج) |

**Metrics:**
- accuracy, overall and per language;
- **unsupported-claim rate**: share of the absent-object probes where the model asserted something;
- whether `describe` mentions the subject;
- latency p50/p95;
- error behaviour: an unreachable server must yield `provider_unavailable`, and a tiny timeout must yield `provider_timeout`.

**Evidence status.** `ai/tests/test_vlm_eval.py` checks the *scoring* with fake providers: a perfect fake scores 100%, and a fake that names "Toyota" is flagged as an unsupported claim. These are **not** model results. Real numbers require a vision-model host (founder decision D-01) and belong in `ai/evaluation/vlm_results/vlm.md`.
