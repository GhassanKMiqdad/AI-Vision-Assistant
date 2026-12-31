/**
 * Pure state for one live agent run, driven by the SSE events (lib/api/agent.ts),
 * plus the presentation helpers the trace and the execution log share.
 * No React here, so it is unit-tested directly.
 */
import type { AgentEvent, AgentRun, AgentStep, Message } from "@/lib/api/types";

export type DetentStatus = "running" | "done" | "error";

/** One tool call: a detent on the trace. */
export interface Detent {
  id: string;
  step: number;
  name: string;
  args: Record<string, unknown>;
  status: DetentStatus;
  /** Clipped observation (JSON text) for done detents. */
  preview: string | null;
  duplicate: boolean;
  code: string | null;
  message: string | null;
  durationMs: number | null;
}

export type RunPhase =
  | "connecting" // request sent, no event yet
  | "thinking" // waiting for the model
  | "working" // at least one tool is running
  | "completed"
  | "failed"
  | "cancelled";

export interface RunState {
  phase: RunPhase;
  task: string;
  allowWrite: boolean;
  run: AgentRun | null;
  userMessage: Message | null;
  assistantMessage: Message | null;
  /** Model turns seen so far. */
  modelSteps: number;
  /** The last model turn asked for no tools: it is writing the answer. */
  answering: boolean;
  detents: Detent[];
  error: { code: string; message: string } | null;
}

export type RunAction =
  | { type: "event"; event: AgentEvent }
  | { type: "cancel" }
  /** Failure outside the stream (HTTP error before streaming, dropped connection). */
  | { type: "fail"; code: string; message: string };

export function initialRun(task: string, allowWrite: boolean): RunState {
  return {
    phase: "connecting",
    task,
    allowWrite,
    run: null,
    userMessage: null,
    assistantMessage: null,
    modelSteps: 0,
    answering: false,
    detents: [],
    error: null,
  };
}

const settled = (s: RunState) => s.phase === "completed" || s.phase === "failed" || s.phase === "cancelled";

function patchDetent(s: RunState, id: string, patch: Partial<Detent>): Detent[] {
  return s.detents.map((d) => (d.id === id ? { ...d, ...patch } : d));
}

function phaseFor(detents: Detent[]): RunPhase {
  return detents.some((d) => d.status === "running") ? "working" : "thinking";
}

export function runReducer(s: RunState, a: RunAction): RunState {
  if (settled(s)) return s;
  if (a.type === "cancel") {
    return {
      ...s,
      phase: "cancelled",
      detents: s.detents.map((d) => (d.status === "running" ? { ...d, status: "error", code: "cancelled", message: null } : d)),
    };
  }
  if (a.type === "fail") {
    return {
      ...s,
      phase: "failed",
      error: { code: a.code, message: a.message },
      detents: s.detents.map((d) => (d.status === "running" ? { ...d, status: "error", code: a.code, message: null } : d)),
    };
  }
  const ev = a.event;
  switch (ev.event) {
    case "run_started":
      return { ...s, phase: "thinking", run: ev.data.run, userMessage: ev.data.user_message };
    case "model_reply":
      return {
        ...s,
        modelSteps: Math.max(s.modelSteps, ev.data.step),
        answering: ev.data.tool_calls.length === 0,
        phase: phaseFor(s.detents),
      };
    case "tool_call": {
      const d: Detent = {
        id: ev.data.id,
        step: ev.data.step,
        name: ev.data.name,
        args: ev.data.arguments && typeof ev.data.arguments === "object" ? ev.data.arguments : {},
        status: "running",
        preview: null,
        duplicate: false,
        code: null,
        message: null,
        durationMs: null,
      };
      // Ids are unique per run; a repeated id replaces (never duplicates) its detent.
      const detents = s.detents.some((x) => x.id === d.id) ? patchDetent(s, d.id, d) : [...s.detents, d];
      return { ...s, phase: "working", answering: false, detents };
    }
    case "tool_result": {
      const detents = patchDetent(s, ev.data.id, {
        status: "done",
        preview: ev.data.preview,
        duplicate: ev.data.duplicate,
        durationMs: ev.data.duration_ms,
      });
      return { ...s, detents, phase: phaseFor(detents) };
    }
    case "tool_error": {
      const detents = patchDetent(s, ev.data.id, {
        status: "error",
        code: ev.data.code,
        message: ev.data.message,
        durationMs: ev.data.duration_ms,
      });
      return { ...s, detents, phase: phaseFor(detents) };
    }
    case "final":
      return { ...s, phase: "completed", run: ev.data.run, assistantMessage: ev.data.assistant_message };
    case "error":
      return {
        ...s,
        phase: "failed",
        run: ev.data.run,
        assistantMessage: ev.data.assistant_message,
        error: { code: ev.data.code, message: ev.data.message },
      };
  }
}

// ---------------------------------------------------------------- presentation

/** Tools the API registers (services/api/ava_api/services/agent_tools.py + compute). */
export const KNOWN_TOOLS = [
  "read_text",
  "extract_fields",
  "describe_image",
  "zoom_and_read",
  "measure_image",
  "search_archive",
  "get_session_text",
  "compare_documents",
  "compute",
  "set_tags",
  "rename_session",
] as const;
export type KnownTool = (typeof KNOWN_TOOLS)[number];

export function isKnownTool(name: string): name is KnownTool {
  return (KNOWN_TOOLS as readonly string[]).includes(name);
}

/** A piece of an argument summary. `tech` parts render as LTR mono islands. */
export interface ArgPart {
  text: string;
  tech: boolean;
}

const n2 = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v.toFixed(2) : "?");
const clip = (s: string, max = 48) => (s.length > max ? `${s.slice(0, max - 1)}…` : s);
const shortId = (v: unknown) => (typeof v === "string" ? v.slice(0, 8) : "?");

/** A one-line, human summary of tool arguments — never a JSON wall. */
export function summarizeArgs(name: string, args: Record<string, unknown>): ArgPart[] {
  switch (name) {
    case "zoom_and_read":
      return [
        { text: `x ${n2(args.x)} · y ${n2(args.y)} · ${n2(args.w)}×${n2(args.h)}`, tech: true },
      ];
    case "search_archive":
      return typeof args.query === "string" ? [{ text: `“${clip(args.query, 40)}”`, tech: false }] : [];
    case "get_session_text":
    case "compare_documents":
      return [{ text: `№ ${shortId(args.session_id)}`, tech: true }];
    case "compute": {
      const values = Array.isArray(args.values) ? args.values.map(String) : [];
      const shown = values.slice(0, 4).map((v) => clip(v, 16)).join(", ") + (values.length > 4 ? ", …" : "");
      return [{ text: `${String(args.operation ?? "?")}(${shown})`, tech: true }];
    }
    case "set_tags":
      return Array.isArray(args.tags) ? [{ text: args.tags.map((t) => clip(String(t), 20)).join(" · "), tech: false }] : [];
    case "rename_session":
      return typeof args.title === "string" ? [{ text: `“${clip(args.title, 40)}”`, tech: false }] : [];
    default: {
      const entries = Object.entries(args);
      if (!entries.length) return [];
      const text = entries
        .slice(0, 3)
        .map(([k, v]) => `${k}=${clip(typeof v === "string" ? v : JSON.stringify(v) ?? "", 20)}`)
        .join(" · ");
      return [{ text: entries.length > 3 ? `${text} · …` : text, tech: true }];
    }
  }
}

/** Durations as an instrument reads them: `48 ms`, `640 ms`, `3.2 s` (Western digits). */
export function seconds(ms: number | null | undefined): string {
  if (ms === null || ms === undefined || !Number.isFinite(ms)) return "—";
  if (ms < 1000) return `${Math.max(0, Math.round(ms))} ms`;
  return `${(ms / 1000).toFixed(1)} s`;
}

/** Pretty-print an observation for the execution log, tolerating clipped JSON. */
export function prettyObservation(raw: unknown, max = 1200): string {
  if (raw === null || raw === undefined) return "";
  const text = typeof raw === "string" ? raw : JSON.stringify(raw);
  let out = text;
  try {
    out = JSON.stringify(JSON.parse(text), null, 2);
  } catch {
    /* clipped by the server — show as is */
  }
  return out.length > max ? `${out.slice(0, max - 1)}…` : out;
}

/** A tool call joined with its outcome, for the execution log. */
export interface LogCall {
  id: string;
  step: number;
  name: string;
  args: Record<string, unknown>;
  status: DetentStatus;
  observation: string | null;
  duplicate: boolean;
  code: string | null;
  message: string | null;
  durationMs: number | null;
}
export interface LogModelTurn {
  step: number;
  content: string;
  durationMs: number | null;
}
export interface LogView {
  turns: { step: number; reply: LogModelTurn | null; calls: LogCall[] }[];
  outcome: { type: "final" | "error"; text: string; code: string | null } | null;
}

const str = (v: unknown): string | null => (typeof v === "string" ? v : null);

/** Group the stored steps (AgentRunDetail.steps) into model turns and their tool calls. */
export function buildLog(steps: AgentStep[]): LogView {
  const byStep = new Map<number, { step: number; reply: LogModelTurn | null; calls: LogCall[] }>();
  const turn = (n: number) => {
    let t = byStep.get(n);
    if (!t) byStep.set(n, (t = { step: n, reply: null, calls: [] }));
    return t;
  };
  const calls = new Map<string, LogCall>();
  let outcome: LogView["outcome"] = null;
  for (const s of [...steps].sort((a, b) => a.seq - b.seq)) {
    const d = s.data ?? {};
    const id = str(d.id) ?? `${s.seq}`;
    if (s.type === "model_reply") {
      turn(s.step).reply = { step: s.step, content: str(d.content) ?? "", durationMs: s.duration_ms };
    } else if (s.type === "tool_call") {
      const c: LogCall = {
        id,
        step: s.step,
        name: str(d.name) ?? s.tool ?? "?",
        args: d.arguments && typeof d.arguments === "object" ? (d.arguments as Record<string, unknown>) : {},
        status: "running",
        observation: null,
        duplicate: false,
        code: null,
        message: null,
        durationMs: null,
      };
      calls.set(id, c);
      turn(s.step).calls.push(c);
    } else if (s.type === "tool_result" || s.type === "tool_error") {
      let c = calls.get(id);
      if (!c) {
        c = {
          id,
          step: s.step,
          name: str(d.name) ?? s.tool ?? "?",
          args: {},
          status: "running",
          observation: null,
          duplicate: false,
          code: null,
          message: null,
          durationMs: null,
        };
        calls.set(id, c);
        turn(s.step).calls.push(c);
      }
      c.status = s.type === "tool_result" ? "done" : "error";
      c.observation = str(d.observation) ?? str(d.preview);
      c.duplicate = d.duplicate === true;
      c.code = str(d.code);
      c.message = str(d.message);
      c.durationMs = s.duration_ms;
    } else if (s.type === "final") {
      outcome = { type: "final", text: str(d.answer) ?? "", code: str(d.status) };
    } else if (s.type === "error") {
      outcome = { type: "error", text: str(d.message) ?? "", code: str(d.code) };
    }
  }
  return { turns: [...byStep.values()].sort((a, b) => a.step - b.step), outcome };
}

/** Agent answers are ordinary messages whose provider is "agent". */
export const isAgentMessage = (m: Message | null | undefined): boolean => m?.provider?.provider === "agent";
