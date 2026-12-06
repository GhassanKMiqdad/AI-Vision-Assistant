# Local AI Setup (free, runs on your machine)

> **For the founder:** everything on the code side is ready. You only need to install Ollama, pull one model, and run three checks.

## ملخص سريع بالعربية

1. ثبّت Ollama من الموقع الرسمي `ollama.com/download` (Windows / macOS / Linux). البرنامج مجاني ومفتوح المصدر.
2. اختر النموذج حسب ذاكرة جهازك من الجدول أدناه. الافتراضي `qwen3:8b` لجهاز بذاكرة 16GB.
3. نزّل النموذج:

   ```bash
   ollama pull qwen3:8b
   ```

4. فعّل الوكيل في المشروع:

   ```bash
   export AVA_AGENT_PROVIDER=ollama
   ```

5. تحقّق بأداة الفحص:

   ```bash
   .venv/bin/python -m ava_ai.doctor
   ```

   يجب أن تظهر علامة ✓ أمام كل البنود.

6. قِس دقة الوكيل:

   ```bash
   .venv/bin/python -m tests.agent_eval.harness --mode live
   ```

## 1. Which model? (choose by your hardware)

The agent needs a model with **reliable tool calling** and good **Arabic**. The **Qwen3** family (Apache-2.0, free for commercial use) has native tool calling in Ollama and strong multilingual and Arabic coverage. Vision is a *separate, optional* model used by the `describe_image` tool.

| Your machine | Agent model (`AVA_AGENT_MODEL`) | Download | RAM/VRAM in use | Optional vision model (`AVA_VISION_MODEL`) |
|---|---|---|---|---|
| 8 GB RAM, no GPU | `qwen3:4b` | ≈2.6 GB | ≈4–5 GB | skip (keep vision `none`) |
| **16 GB RAM** or 8 GB GPU *(recommended default)* | **`qwen3:8b`** | ≈5.2 GB | ≈7–8 GB | `qwen2.5vl:7b` (≈6 GB) only with ≥24 GB RAM or a GPU, because both models then share memory |
| 32 GB RAM or 16–24 GB GPU | `qwen3:14b` | ≈9.3 GB | ≈11–12 GB | `qwen2.5vl:7b` |
| Apple Silicon M1–M4 | Same rows by unified memory | | | Metal acceleration is automatic |

**Notes:**
- Sizes are Ollama's default 4-bit quantisations, as typically listed. Confirm them on the model page when you pull. I could not reach ollama.com from the development container to re-verify today.
- **Speed:**
  - On CPU only, an 8B model answers one agent step in roughly 10–60 s, and a multi-step run takes minutes. The UI streams each step, so the wait is visible.
  - With a GPU it's seconds.
- `qwen2.5vl:3b` would fit small machines for vision, but its licence is **non-commercial**. It's acceptable for a portfolio demo, not for a commercial launch.
- If your machine is too weak, see §6 (alternatives).

## 2. Install and run (exact commands)

**Linux:**

```bash
curl -fsSL https://ollama.com/install.sh | sh
```

```bash
ollama serve
```

`ollama serve` starts the server on `http://localhost:11434`. It usually runs as a service automatically after install.

**macOS / Windows:** install the app from `https://ollama.com/download`; it runs in the background.

**Pull the agent model.** Pick the row that matches your machine:

```bash
ollama pull qwen3:8b
```

**Optional:** a vision model for real image descriptions:

```bash
ollama pull qwen2.5vl:7b
```

## 3. Configure the project

Set the variables in the shell (or the `.env` file) the API runs from:

```bash
export AVA_AGENT_PROVIDER=ollama
export AVA_AGENT_MODEL=qwen3:8b               # or qwen3:4b / qwen3:14b
export AVA_AGENT_BASE_URL=http://localhost:11434
# optional vision:
export AVA_VISION_PROVIDER=ollama
export AVA_VISION_MODEL=qwen2.5vl:7b
```

**Docker:** put the same keys in `infrastructure/docker/.env`. To reach Ollama running on the host, use:

```bash
AVA_AGENT_BASE_URL=http://host.docker.internal:11434
```

On Linux, also add `extra_hosts: ["host.docker.internal:host-gateway"]` to the api service in compose, or run the `ollama` profile service.

## 4. Verify it works

```bash
.venv/bin/python -m ava_ai.doctor
```

Expected output:

```
✓ Tesseract OCR: tesseract 5.x ara+eng
✓ Agent configured: ollama · qwen3:8b
✓ Agent server reachable: Ollama 0.x at http://localhost:11434
✓ Agent model pulled: qwen3:8b
✓ Tool calling: model called compute{'operation': 'sum', 'values': ['46.73', '4.67']} in 4.2s
All checks passed.
```

Then start the API and web app (see the root README). Then:
- `GET /api/v1/capabilities` shows `agent.mode = "live"`;
- the **Agent** mode appears enabled in the session interview.

## 5. Measure the agent (real accuracy)

```bash
.venv/bin/python -m tests.agent_eval.harness --mode live --out ai/evaluation/agent_results
```

This creates `ai/evaluation/agent_results/live.md` and `live.json`. The evaluation:
- runs 8 scenarios with known answers: totals in Arabic and English, exact tip arithmetic, a cross-receipt difference, permission denial and grant, honest description without a vision model, and prompt-injection resistance;
- uses the real API, tools, OCR and database;
- applies a pass bar (`AVA_AGENT_EVAL_LIVE=1 pytest tests/agent_eval`) of **100% policy compliance** and **≥75% task success**.

### Vision model (optional)

After `ollama pull qwen2.5vl:7b` and `AVA_VISION_PROVIDER=ollama`, run:

```bash
.venv/bin/python -m ava_ai.evaluation.vlm --out ai/evaluation/vlm_results
```

This measures accuracy (Arabic and English), the unsupported-claim rate, latency, and error behaviour on synthetic scenes (AI_MODEL_EVALUATION.md §12).

## 6. If the model is too slow or too big

| Option | Cost | Notes |
|---|---|---|
| `qwen3:4b` or `qwen3:1.7b` | Free | Faster, weaker at multi-step planning. Re-run the evaluation to see the effect |
| LM Studio / llama.cpp server (OpenAI-compatible) | Free | Set `AVA_AGENT_PROVIDER=openai_compatible`, `AVA_AGENT_BASE_URL=http://localhost:1234/v1` and `AVA_AGENT_MODEL=<served name>` |
| A free GPU notebook (Kaggle / Colab) running Ollama or vLLM | Free with quotas | Demo only. Sessions expire, and you must expose the port yourself. Do not send private images there |
| Paid APIs | Paid | **Not authorised.** The code supports OpenAI-compatible endpoints, but none is configured |
