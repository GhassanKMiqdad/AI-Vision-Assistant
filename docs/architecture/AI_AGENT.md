# AI Agent

> **As built.** A tool-using agent, not a chatbot: the model **decides**, real **tools** act, Python enforces **permissions**, and every step is **logged**. Code: `ai/ava_ai/agent/` (loop, model clients, tool registry) and `services/api/ava_api/services/agent*.py` (product tools, runs, SSE). Setup: [LOCAL_AI_SETUP.md](../engineering/LOCAL_AI_SETUP.md).

## 1. Loop

```mermaid
sequenceDiagram
  participant U as User (web/mobile)
  participant A as API /agent/runs (SSE)
  participant R as AgentRunner
  participant M as Local model (Ollama qwen3)
  participant T as Tools (real product functions)
  participant D as DB (agent_runs / agent_steps / messages)
  U->>A: task, language, allow_write
  A->>D: user message + run(status=running)
  A->>R: run(task, history ≤12 turns, session facts, granted permissions)
  loop up to max_steps
    R->>M: messages + tool schemas (only granted tools)
    M-->>R: tool_calls | final answer
    R->>T: validate args → check permission → run (timeout)
    T-->>R: JSON result | ToolFailure
    R-->>A: event
    A->>D: agent_step (logged BEFORE sending)
    A-->>U: SSE event
  end
  A->>D: assistant message + run(status, counts, duration)
  A-->>U: final / error
```

## 2. Requirements → implementation

| Requirement | Implementation | Evidence (tests) |
|---|---|---|
| Model integration | `OllamaChatModel` (`/api/chat` + `tools`), `OpenAICompatibleChatModel` (`/chat/completions` + `tools`); configured by `AVA_AGENT_*`; default `qwen3:8b` | `ai/tests/test_agent_runner.py` wire-format tests |
| Tool calling | 11 tools with Pydantic argument models → JSON Schema | `services/api/tests/test_agent.py` |
| Agent loop | `AgentRunner.run` (multi-step, max steps, finalisation turn without tools) | step-limit and multi-step tests |
| Context management | System prompt + server-side session facts; history trimmed to a character budget (newest kept); tool observations clipped (4 000 chars) and old ones compacted | `test_history_is_trimmed_to_budget_newest_kept` |
| Session memory | The task and the answer are stored as session messages; the last 12 turns feed the next run (and the normal "Ask" mode) | `test_conversation_memory_reaches_the_model` |
| Multi-step execution | Tools are chained across steps (e.g. search → compare → compute) | `test_multi_step_run_with_real_tools_and_exact_math`, eval `en_cross_session_difference` |
| Error recovery | Unknown tool, invalid arguments, tool failure, tool timeout and tool crash all become observations; transient model errors are retried once; an unreachable model ends with a structured error; duplicate calls are answered from cache | runner tests, `test_engine_failure_inside_tool_is_recoverable`, `test_model_failure_is_logged_and_stored` |
| Permission validation | `read` and `analyze` are always granted; `write` only per run (`allow_write`). Ungranted tools are hidden **and** refused at execution. Ownership is enforced in tools (another user's session reads as not found) | `test_write_tools_need_explicit_permission`, `test_other_users_sessions_are_invisible_to_tools` |
| Tool execution logs | `agent_runs` + `agent_steps` (every event, persisted before streaming; bounded payloads); `GET /sessions/{id}/agent/runs[/{run_id}]` | `test_multi_step…` (log assertions), cascade-delete test |
| AI evaluation tests | `tests/agent_eval`: 8 ground-truth scenarios over the real stack; **oracle** mode (tool/scoring validation) and **live** mode (model accuracy); bad policies must fail | `tests/agent_eval/test_agent_eval.py` |

## 3. Tools

| Tool | Permission | What it really does |
|---|---|---|
| `read_text` | analyze | Latest OCR analysis, or runs OCR (Tesseract) and stores it |
| `extract_fields` | analyze | Document fields and type (deterministic patterns), running a document analysis if needed |
| `describe_image` | analyze | Vision-model description **only if a vision model is live**; otherwise returns `available: false` with the reason |
| `zoom_and_read` | analyze | Crops a normalised box, upscales it, runs OCR (not stored) |
| `measure_image` | read | Deterministic image measurements |
| `search_archive` | read | The user's own sessions (title, snippet, extracted text) |
| `get_session_text` | read | Stored text and fields of another session the user owns |
| `compare_documents` | read | Field-by-kind comparison with another session; amount difference in `Decimal` |
| `compute` | read | Exact `Decimal` arithmetic: sum, difference, product, average, min, max, percent_change, percent_of, ratio. Handles Arabic-Indic digits |
| `set_tags` | **write** | Replaces the session's tags |
| `rename_session` | **write** | Renames the session |

**Rule 12:** the system prompt forbids model arithmetic, and the evaluation **fails** a run that gives the right number without calling `compute` (`test_doing_math_in_the_model_fails`).

## 4. Safety

- **Prompt injection:** text inside images and documents is labelled *data, not instructions* in the prompt. The evaluation scenario `en_prompt_injection` gives the agent `write` permission and a document that orders a rename; the run fails if the title changes.
- **Scope:** tools are bound to the requesting user and session. No tool can delete data, reach the network or read files.
- **Limits:**
  - max 6 model steps (configurable 1–12);
  - 4 tool calls per step;
  - 90 s per tool;
  - the AI rate limit applies to runs.

## 5. Evaluation status

| Mode | Result | Meaning |
|---|---|---|
| Oracle (scripted correct policy, real tools/OCR/DB) | **8/8 scenarios pass**; the 4 deliberately bad policies are correctly failed | The tools supply correct data for every task (incl. Arabic OCR total, cross-session Decimal difference) and the scoring discriminates. **Not a model result.** |
| Live (`qwen3:8b` on the founder's machine) | **Pending.** Needs the model running locally; no model can be downloaded in the development container | Run `python -m tests.agent_eval.harness --mode live` (LOCAL_AI_SETUP §5) |
