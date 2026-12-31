import { describe, expect, it } from "vitest";
import type { AgentEvent, AgentRun, AgentStep, Message } from "@/lib/api/types";
import { buildLog, initialRun, prettyObservation, runReducer, seconds, summarizeArgs, type RunState } from "./agentState";

const run: AgentRun = {
  id: "r1",
  session_id: "s1",
  task: "t",
  language: "en",
  status: "running",
  provider: "ollama",
  model: "m",
  mode: "live",
  permissions: ["analyze", "read"],
  answer: null,
  error: null,
  step_count: 0,
  tool_call_count: 0,
  user_message_id: "u1",
  assistant_message_id: null,
  duration_ms: null,
  created_at: "2026-11-30T10:00:00Z",
  completed_at: null,
};
const user: Message = { id: "u1", session_id: "s1", role: "user", content: "t", provider: null, status: "completed", error: null, created_at: run.created_at, grounding_analysis_id: null };
const assistant: Message = { ...user, id: "a1", role: "assistant", content: "done", provider: { provider: "agent", model: "m", mode: "live" } };

const apply = (events: AgentEvent[], s: RunState = initialRun("t", false)) =>
  events.reduce((acc, event) => runReducer(acc, { type: "event", event }), s);

describe("runReducer", () => {
  it("walks connecting → thinking → working → thinking → completed", () => {
    let s = initialRun("t", true);
    expect(s.phase).toBe("connecting");
    s = apply([{ event: "run_started", data: { run, user_message: user } }], s);
    expect(s.phase).toBe("thinking");
    expect(s.userMessage?.id).toBe("u1");
    s = apply([{ event: "model_reply", data: { step: 1, tool_calls: ["read_text"], content: "" } }], s);
    s = apply([{ event: "tool_call", data: { step: 1, id: "c1", name: "read_text", arguments: {} } }], s);
    expect(s.phase).toBe("working");
    expect(s.detents).toMatchObject([{ id: "c1", status: "running" }]);
    s = apply([{ event: "tool_result", data: { step: 1, id: "c1", name: "read_text", preview: "{}", duplicate: true, duration_ms: 640 } }], s);
    expect(s.phase).toBe("thinking");
    expect(s.detents[0]).toMatchObject({ status: "done", durationMs: 640, duplicate: true });
    expect(s.answering).toBe(false);
    s = apply([{ event: "model_reply", data: { step: 2, tool_calls: [], content: "done" } }], s);
    expect(s.answering).toBe(true);
    expect(s.modelSteps).toBe(2);
    s = apply([{ event: "final", data: { run: { ...run, status: "completed" }, assistant_message: assistant } }], s);
    expect(s.phase).toBe("completed");
    expect(s.assistantMessage?.content).toBe("done");
    expect(s.allowWrite).toBe(true);
  });

  it("keeps detents in call order and marks tool errors with their message", () => {
    const s = apply([
      { event: "run_started", data: { run, user_message: user } },
      { event: "tool_call", data: { step: 1, id: "a", name: "zoom_and_read", arguments: { x: 0.1, y: 0.2, w: 0.001, h: 0.001 } } },
      { event: "tool_call", data: { step: 1, id: "b", name: "read_text", arguments: {} } },
      { event: "tool_error", data: { step: 1, id: "a", name: "zoom_and_read", code: "invalid_arguments", message: "too small", duration_ms: 3 } },
    ]);
    expect(s.detents.map((d) => [d.id, d.status])).toEqual([
      ["a", "error"],
      ["b", "running"],
    ]);
    expect(s.detents[0]).toMatchObject({ code: "invalid_arguments", message: "too small" });
    expect(s.phase).toBe("working");
  });

  it("records the error event, and nothing changes after a terminal state", () => {
    const s = apply([
      { event: "run_started", data: { run, user_message: user } },
      { event: "error", data: { run: { ...run, status: "failed" }, assistant_message: { ...assistant, status: "failed" }, code: "provider_timeout", message: "slow" } },
      { event: "tool_call", data: { step: 2, id: "late", name: "read_text", arguments: {} } },
    ]);
    expect(s.phase).toBe("failed");
    expect(s.error).toEqual({ code: "provider_timeout", message: "slow" });
    expect(s.detents).toHaveLength(0);
  });

  it("cancel stops running detents; fail keeps the client error", () => {
    const started = apply([
      { event: "run_started", data: { run, user_message: user } },
      { event: "tool_call", data: { step: 1, id: "c", name: "read_text", arguments: {} } },
    ]);
    const cancelled = runReducer(started, { type: "cancel" });
    expect(cancelled.phase).toBe("cancelled");
    expect(cancelled.detents[0]).toMatchObject({ status: "error", code: "cancelled" });
    const failed = runReducer(started, { type: "fail", code: "stream_interrupted", message: "x" });
    expect(failed.phase).toBe("failed");
    expect(failed.error?.code).toBe("stream_interrupted");
  });
});

describe("summaries", () => {
  it("summarises arguments without JSON walls", () => {
    expect(summarizeArgs("read_text", {})).toEqual([]);
    expect(summarizeArgs("zoom_and_read", { x: 0.2, y: 0.1, w: 0.5, h: 0.125 })).toEqual([
      { text: "x 0.20 · y 0.10 · 0.50×0.13", tech: true },
    ]);
    expect(summarizeArgs("search_archive", { query: "إيصال", limit: 5 })).toEqual([{ text: "“إيصال”", tech: false }]);
    expect(summarizeArgs("compute", { operation: "sum", values: ["1", "2", "3", "4", "5"] })[0].text).toBe("sum(1, 2, 3, 4, …)");
    expect(summarizeArgs("get_session_text", { session_id: "6f1c1f9e-6a8e-4b8e" })[0].text).toBe("№ 6f1c1f9e");
    expect(summarizeArgs("set_tags", { tags: ["a", "b"] })[0]).toEqual({ text: "a · b", tech: false });
    expect(summarizeArgs("mystery", { a: 1, b: "two", c: [3], d: 4 })[0].text).toBe('a=1 · b=two · c=[3] · …');
  });

  it("formats seconds and observations", () => {
    expect(seconds(3240)).toBe("3.2 s");
    expect(seconds(48)).toBe("48 ms");
    expect(seconds(null)).toBe("—");
    expect(prettyObservation('{"a":1}')).toBe('{\n  "a": 1\n}');
    expect(prettyObservation('{"text":"clipped …[truncated]')).toBe('{"text":"clipped …[truncated]');
  });
});

describe("buildLog", () => {
  const step = (seq: number, s: number, type: string, data: Record<string, unknown>, ms: number | null = null): AgentStep => ({
    seq,
    step: s,
    type,
    tool: typeof data.name === "string" ? data.name : null,
    data,
    duration_ms: ms,
    created_at: run.created_at,
  });

  it("groups steps into model turns with matched tool outcomes", () => {
    const log = buildLog([
      step(1, 1, "model_reply", { content: "", tool_calls: ["read_text", "zoom_and_read"] }, 800),
      step(2, 1, "tool_call", { id: "c1", name: "read_text", arguments: {} }),
      step(3, 1, "tool_result", { id: "c1", name: "read_text", observation: '{"text":"hi"}', duplicate: false }, 600),
      step(4, 1, "tool_call", { id: "c2", name: "zoom_and_read", arguments: { x: 0, y: 0, w: 0.001, h: 0.001 } }),
      step(5, 1, "tool_error", { id: "c2", name: "zoom_and_read", code: "invalid_arguments", message: "small" }, 2),
      step(6, 2, "model_reply", { content: "Answer", tool_calls: [] }, 900),
      step(7, 2, "final", { answer: "Answer", status: "step_limit" }),
    ]);
    expect(log.turns.map((t) => t.step)).toEqual([1, 2]);
    expect(log.turns[0].calls.map((c) => [c.name, c.status, c.durationMs])).toEqual([
      ["read_text", "done", 600],
      ["zoom_and_read", "error", 2],
    ]);
    expect(log.turns[0].calls[0].observation).toBe('{"text":"hi"}');
    expect(log.turns[0].calls[1]).toMatchObject({ code: "invalid_arguments", message: "small" });
    expect(log.outcome).toEqual({ type: "final", text: "Answer", code: "step_limit" });
  });

  it("records an error outcome", () => {
    expect(buildLog([step(1, 1, "error", { code: "provider_timeout", message: "slow" })]).outcome).toEqual({
      type: "error",
      text: "slow",
      code: "provider_timeout",
    });
  });
});
