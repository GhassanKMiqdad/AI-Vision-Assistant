import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError } from "./client";
import { SSEParser, readAgentEvents, runAgent, streamAgentRun, toAgentEvent } from "./agent";
import type { AgentEvent, AgentRun, Message } from "./types";

const enc = new TextEncoder();

const run: AgentRun = {
  id: "run-1",
  session_id: "s1",
  task: "ما المجموع؟",
  language: "ar",
  status: "running",
  provider: "ollama",
  model: "qwen2.5:7b",
  mode: "live",
  permissions: ["analyze", "read"],
  answer: null,
  error: null,
  step_count: 0,
  tool_call_count: 0,
  user_message_id: "m1",
  assistant_message_id: null,
  duration_ms: null,
  created_at: "2026-11-30T10:00:00Z",
  completed_at: null,
};
const msg = (over: Partial<Message> = {}): Message => ({
  id: "m1",
  session_id: "s1",
  role: "user",
  content: "ما المجموع؟",
  provider: null,
  status: "completed",
  error: null,
  grounding_analysis_id: null,
  created_at: "2026-11-30T10:00:00Z",
  ...over,
});

const frame = (event: string, data: unknown) => `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;

const HAPPY = [
  frame("run_started", { run, user_message: msg() }),
  ": keep-alive\n\n",
  frame("model_reply", { step: 1, tool_calls: ["read_text"], content: "" }),
  frame("tool_call", { step: 1, id: "c1", name: "read_text", arguments: {} }),
  frame("tool_result", { step: 1, id: "c1", name: "read_text", preview: '{"text":"المجموع ١٢٥٫٥٠"}', duplicate: false, duration_ms: 640 }),
  frame("final", {
    run: { ...run, status: "completed", tool_call_count: 1, duration_ms: 3200, assistant_message_id: "m2" },
    assistant_message: msg({ id: "m2", role: "assistant", content: "المجموع ١٢٥٫٥٠ ريالًا.", provider: { provider: "agent", model: "qwen2.5:7b", mode: "live" } }),
  }),
].join("");

/** A byte stream that delivers `bytes` in the given chunk sizes. */
function chunked(bytes: Uint8Array, sizes: number[] | number): ReadableStream<Uint8Array> {
  let offset = 0;
  let i = 0;
  return new ReadableStream({
    pull(ctrl) {
      if (offset >= bytes.length) return ctrl.close();
      const n = Array.isArray(sizes) ? (sizes[i++ % sizes.length] ?? 1) : sizes;
      ctrl.enqueue(bytes.slice(offset, offset + n));
      offset += n;
    },
  });
}

async function collect(stream: ReadableStream<Uint8Array>, signal?: AbortSignal) {
  const out: AgentEvent[] = [];
  for await (const ev of readAgentEvents(stream, signal)) out.push(ev);
  return out;
}

describe("SSEParser", () => {
  it("parses frames, multi-line data and ignores comments", () => {
    const p = new SSEParser();
    const frames = p.push(": keep-alive\n\nevent: a\ndata: one\ndata: two\n\ndata:x\n\n");
    expect(frames).toEqual([
      { event: "a", data: "one\ntwo", id: undefined },
      { event: "message", data: "x", id: undefined },
    ]);
  });

  it("handles frames split at every possible byte boundary", () => {
    const text = "event: tool_call\r\ndata: {\"a\":1}\r\n\r\n: ping\r\rdata: z\r\r";
    for (let cut = 1; cut < text.length; cut++) {
      const p = new SSEParser();
      const frames = [...p.push(text.slice(0, cut)), ...p.push(text.slice(cut))];
      expect(frames, `cut at ${cut}`).toEqual([
        { event: "tool_call", data: '{"a":1}', id: undefined },
        { event: "message", data: "z", id: undefined },
      ]);
    }
  });

  it("discards an unterminated frame at end of stream", () => {
    const p = new SSEParser();
    expect(p.push("event: final\ndata: {}")).toEqual([]);
    expect(p.end()).toEqual([]);
  });
});

describe("readAgentEvents", () => {
  it("yields typed events in order, skipping keep-alives", async () => {
    const events = await collect(chunked(enc.encode(HAPPY), 4096));
    expect(events.map((e) => e.event)).toEqual(["run_started", "model_reply", "tool_call", "tool_result", "final"]);
    const final = events[4];
    expect(final.event === "final" && final.data.assistant_message?.content).toBe("المجموع ١٢٥٫٥٠ ريالًا.");
  });

  it("decodes Arabic split mid-character across chunks (1-byte and odd chunk sizes)", async () => {
    for (const sizes of [1, 2, 3, [5, 1, 7]]) {
      const events = await collect(chunked(enc.encode(HAPPY), sizes));
      expect(events).toHaveLength(5);
      const tr = events[3];
      expect(tr.event === "tool_result" && tr.data.preview).toBe('{"text":"المجموع ١٢٥٫٥٠"}');
    }
  });

  it("ignores unknown event names", async () => {
    const body = frame("progress", { pct: 10 }) + frame("error", { run, assistant_message: null, code: "provider_timeout", message: "slow" });
    const events = await collect(chunked(enc.encode(body), 7));
    expect(events.map((e) => e.event)).toEqual(["error"]);
  });

  it("stops after the terminal event even if more bytes follow", async () => {
    const body = HAPPY + frame("tool_call", { step: 9, id: "x", name: "late", arguments: {} });
    const events = await collect(chunked(enc.encode(body), 64));
    expect(events.at(-1)?.event).toBe("final");
  });

  it("reports a stream that ends without a terminal event", async () => {
    const body = frame("run_started", { run, user_message: msg() });
    const err = await collect(chunked(enc.encode(body), 16)).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ApiError);
    expect((err as ApiError).code).toBe("stream_interrupted");
  });

  it("treats malformed JSON in a known event as a protocol error", () => {
    expect(() => toAgentEvent({ event: "final", data: "{oops" })).toThrow(ApiError);
  });
});

describe("streamAgentRun", () => {
  const fetchMock = vi.fn();
  beforeEach(() => {
    fetchMock.mockReset();
    vi.stubGlobal("fetch", fetchMock);
  });
  afterEach(() => vi.unstubAllGlobals());

  const sse = (text: string) =>
    new Response(chunked(enc.encode(text), 11), { status: 200, headers: { "Content-Type": "text/event-stream" } });
  const envelope = (status: number, code: string, headers: Record<string, string> = {}) =>
    new Response(JSON.stringify({ error: { code, message: code, details: null, request_id: "req-9" } }), {
      status,
      headers: { "Content-Type": "application/json", ...headers },
    });

  it("POSTs with the web headers, CSRF, cookies and allow_write", async () => {
    fetchMock.mockResolvedValue(sse(HAPPY));
    const seen: string[] = [];
    const terminal = await runAgent("s1", { task: "t", language: "ar", allow_write: true }, (e) => seen.push(e.event));
    const [url, init] = fetchMock.mock.calls[0];
    const headers = new Headers(init.headers);
    expect(url).toBe("/api/v1/sessions/s1/agent/runs");
    expect(init.method).toBe("POST");
    expect(init.credentials).toBe("include");
    expect(headers.get("X-AVA-Client")).toBe("web");
    expect(headers.get("X-AVA-CSRF")).toBe("1");
    expect(headers.get("Accept")).toBe("text/event-stream");
    expect(JSON.parse(init.body as string)).toEqual({ task: "t", language: "ar", allow_write: true });
    expect(seen).toEqual(["run_started", "model_reply", "tool_call", "tool_result", "final"]);
    expect(terminal.event).toBe("final");
  });

  it.each([
    [503, "provider_unavailable"],
    [429, "rate_limited"],
    [404, "not_found"],
  ])("maps a %i envelope to ApiError(%s) before streaming", async (status, code) => {
    fetchMock.mockResolvedValue(envelope(status, code, status === 429 ? { "Retry-After": "30" } : {}));
    const err = (await runAgent("s1", { task: "t" }, () => {}).catch((e: unknown) => e)) as ApiError;
    expect(err).toBeInstanceOf(ApiError);
    expect(err.code).toBe(code);
    expect(err.status).toBe(status);
    if (status === 429) expect(err.retryAfter).toBe(30);
  });

  it("refreshes once on 401 before the stream starts", async () => {
    fetchMock
      .mockResolvedValueOnce(envelope(401, "unauthorized"))
      .mockResolvedValueOnce(new Response("{}", { status: 200 }))
      .mockResolvedValueOnce(sse(HAPPY));
    const terminal = await runAgent("s1", { task: "t" }, () => {});
    expect(terminal.event).toBe("final");
    expect(fetchMock.mock.calls.map((c) => c[0])).toEqual([
      "/api/v1/sessions/s1/agent/runs",
      "/api/v1/auth/refresh",
      "/api/v1/sessions/s1/agent/runs",
    ]);
  });

  it("cancels with AbortController mid-stream", async () => {
    const ctrl = new AbortController();
    // A stream that sends run_started and then never ends.
    const body = new ReadableStream<Uint8Array>({
      start(c) {
        c.enqueue(enc.encode(frame("run_started", { run, user_message: msg() })));
      },
    });
    fetchMock.mockResolvedValue(new Response(body, { status: 200 }));
    const iter = streamAgentRun("s1", { task: "t" }, { signal: ctrl.signal });
    const first = await iter.next();
    expect((first.value as AgentEvent).event).toBe("run_started");
    const pending = iter.next();
    ctrl.abort();
    const err = (await pending.catch((e: unknown) => e)) as ApiError;
    expect(err).toBeInstanceOf(ApiError);
    expect(err.code).toBe("aborted");
    expect((await iter.next()).done).toBe(true);
  });

  it("maps an abort before the response to ApiError(aborted)", async () => {
    fetchMock.mockRejectedValue(new DOMException("aborted", "AbortError"));
    const err = (await runAgent("s1", { task: "t" }, () => {}).catch((e: unknown) => e)) as ApiError;
    expect(err.code).toBe("aborted");
  });
});
