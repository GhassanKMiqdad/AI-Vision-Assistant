/**
 * Agent runs (API_SPECIFICATION §6): POST /sessions/{id}/agent/runs answers with
 * `text/event-stream`. The stream is read incrementally from `response.body`.
 *
 * Starting the run goes through the shared `request()` so it carries the same
 * headers (X-AVA-Client, X-AVA-CSRF, cookies), refreshes once on 401 *before* the
 * stream starts, and maps a non-200 JSON envelope (503 provider_unavailable, 429,
 * 404, 422) to the typed ApiError. Once streaming, an abort or a dropped connection
 * also surfaces as ApiError (`aborted` / `stream_interrupted` / `network_error`).
 */
import { ApiError, request } from "./client";
import type { AgentEvent, AgentEventName, CreateAgentRunRequest } from "./types";

/** One dispatched Server-Sent Events frame. */
export interface SSEFrame {
  event: string;
  data: string;
  id?: string;
}

/**
 * Incremental SSE parser (WHATWG "event stream interpretation", minus `retry`).
 * Feed it decoded text in arbitrary chunks; it returns every frame completed so far.
 * Lines end in LF, CRLF or CR (a CR at the end of a chunk waits for the next one);
 * a blank line dispatches; lines starting with `:` are comments (keep-alives).
 */
export class SSEParser {
  private buffer = "";
  private event = "";
  private data: string[] = [];
  private id: string | undefined;
  /** The previous chunk ended in CR: a LF opening this one belongs to it (CRLF). */
  private skipLF = false;

  push(chunk: string): SSEFrame[] {
    if (this.skipLF && chunk.startsWith("\n")) chunk = chunk.slice(1);
    this.skipLF = false;
    this.buffer += chunk;
    const out: SSEFrame[] = [];
    let start = 0;
    for (let i = 0; i < this.buffer.length; i++) {
      const ch = this.buffer[i];
      if (ch !== "\n" && ch !== "\r") continue;
      this.line(this.buffer.slice(start, i), out);
      if (ch === "\r") {
        if (i === this.buffer.length - 1) this.skipLF = true;
        else if (this.buffer[i + 1] === "\n") i += 1;
      }
      start = i + 1;
    }
    this.buffer = this.buffer.slice(start);
    return out;
  }

  /** End of stream: an unterminated frame is discarded, as the spec requires. */
  end(): SSEFrame[] {
    this.buffer = "";
    this.skipLF = false;
    this.reset();
    return [];
  }

  private line(line: string, out: SSEFrame[]) {
    if (line === "") {
      if (this.data.length) out.push({ event: this.event || "message", data: this.data.join("\n"), id: this.id });
      this.reset();
      return;
    }
    if (line.startsWith(":")) return; // comment / keep-alive
    const colon = line.indexOf(":");
    const field = colon === -1 ? line : line.slice(0, colon);
    let value = colon === -1 ? "" : line.slice(colon + 1);
    if (value.startsWith(" ")) value = value.slice(1);
    if (field === "event") this.event = value;
    else if (field === "data") this.data.push(value);
    else if (field === "id" && !value.includes("\0")) this.id = value;
  }

  private reset() {
    this.event = "";
    this.data = [];
  }
}

const EVENT_NAMES: ReadonlySet<string> = new Set<AgentEventName>([
  "run_started",
  "model_reply",
  "tool_call",
  "tool_result",
  "tool_error",
  "final",
  "error",
]);

export const isTerminal = (e: AgentEvent): boolean => e.event === "final" || e.event === "error";

/**
 * Turn a frame into a typed agent event. Unknown event names return null (forward
 * compatible); a known event whose data is not a JSON object is a protocol error.
 */
export function toAgentEvent(frame: SSEFrame): AgentEvent | null {
  if (!EVENT_NAMES.has(frame.event)) return null;
  let data: unknown;
  try {
    data = JSON.parse(frame.data);
  } catch {
    throw new ApiError({ status: 200, code: "stream_interrupted", message: `Malformed ${frame.event} event` });
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    throw new ApiError({ status: 200, code: "stream_interrupted", message: `Malformed ${frame.event} event` });
  }
  return { event: frame.event, data } as AgentEvent;
}

/** Decode a byte stream into agent events; stops after the terminal event. */
export async function* readAgentEvents(
  body: ReadableStream<Uint8Array>,
  signal?: AbortSignal,
): AsyncGenerator<AgentEvent, void, undefined> {
  const reader = body.getReader();
  const decoder = new TextDecoder("utf-8");
  const parser = new SSEParser();
  // fetch() aborts its body stream itself; cancelling here also covers any other source.
  const onAbort = () => void reader.cancel().catch(() => {});
  signal?.addEventListener("abort", onAbort);
  let done = false;
  try {
    while (!done) {
      if (signal?.aborted) throw abortError();
      let chunk: ReadableStreamReadResult<Uint8Array>;
      try {
        chunk = await reader.read();
      } catch (e) {
        if (signal?.aborted || (e instanceof DOMException && e.name === "AbortError")) throw abortError();
        throw new ApiError({ status: 0, code: "network_error", message: "The event stream failed" });
      }
      if (signal?.aborted) throw abortError();
      const text = chunk.done ? decoder.decode() : decoder.decode(chunk.value, { stream: true });
      const frames = chunk.done ? [...parser.push(text), ...parser.end()] : parser.push(text);
      for (const frame of frames) {
        const ev = toAgentEvent(frame);
        if (!ev) continue;
        yield ev;
        if (isTerminal(ev)) {
          done = true;
          break;
        }
      }
      if (chunk.done && !done) {
        throw new ApiError({ status: 200, code: "stream_interrupted", message: "The stream ended before the run finished" });
      }
    }
  } finally {
    signal?.removeEventListener("abort", onAbort);
    // Release the connection: after the terminal event, on abort, or on error.
    reader.cancel().catch(() => {});
  }
}

function abortError() {
  return new ApiError({ status: 0, code: "aborted", message: "Request aborted" });
}

export interface StartAgentRunOptions {
  signal?: AbortSignal;
}

/**
 * Start an agent run and iterate its events:
 *
 *   for await (const ev of streamAgentRun(id, { task, allow_write: false }, { signal })) …
 *
 * Throws ApiError before the first event for a non-200 answer (envelope mapped), and
 * during iteration for an abort or a stream that ends without `final` / `error`.
 */
export async function* streamAgentRun(
  sessionId: string,
  body: CreateAgentRunRequest,
  opts: StartAgentRunOptions = {},
): AsyncGenerator<AgentEvent, void, undefined> {
  const res = await request<Response>(`/sessions/${encodeURIComponent(sessionId)}/agent/runs`, {
    method: "POST",
    body,
    signal: opts.signal,
    raw: true,
    accept: "text/event-stream",
  });
  if (!res.body) {
    throw new ApiError({ status: res.status, code: "stream_interrupted", message: "The response has no body" });
  }
  yield* readAgentEvents(res.body, opts.signal);
}

/** Callback form: resolves with the terminal event. */
export async function runAgent(
  sessionId: string,
  body: CreateAgentRunRequest,
  onEvent: (e: AgentEvent) => void,
  opts: StartAgentRunOptions = {},
): Promise<Extract<AgentEvent, { event: "final" | "error" }>> {
  for await (const ev of streamAgentRun(sessionId, body, opts)) {
    onEvent(ev);
    if (ev.event === "final" || ev.event === "error") return ev;
  }
  throw new ApiError({ status: 200, code: "stream_interrupted", message: "The stream ended before the run finished" });
}
