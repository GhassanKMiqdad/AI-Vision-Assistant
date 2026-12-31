import { describe, expect, it, vi } from "vitest";
import { fireEvent, screen } from "@testing-library/react";
import { renderWithLocale } from "@/test/render";
import { AgentControls } from "./AgentControls";
import { AgentTrace } from "./AgentTrace";
import { AgentStamp } from "./AgentStamp";
import { initialRun, runReducer, type RunState } from "./agentState";
import type { AgentRun, Message } from "@/lib/api/types";

const run: AgentRun = {
  id: "r1",
  session_id: "s1",
  task: "t",
  language: "ar",
  status: "completed",
  provider: "ollama",
  model: "qwen2.5:7b",
  mode: "live",
  permissions: ["analyze", "read"],
  answer: "x",
  error: null,
  step_count: 3,
  tool_call_count: 3,
  user_message_id: "u1",
  assistant_message_id: "a1",
  duration_ms: 3240,
  created_at: "2026-11-30T10:00:00Z",
  completed_at: "2026-11-30T10:00:03Z",
};
const answer: Message = {
  id: "a1",
  session_id: "s1",
  role: "assistant",
  content: "x",
  provider: { provider: "agent", model: "qwen2.5:7b", mode: "live" },
  grounding_analysis_id: null,
  status: "completed",
  error: null,
  created_at: run.created_at,
};

function liveState(): RunState {
  let s = initialRun("What does the sign say?", false);
  const ev = (event: Parameters<typeof runReducer>[1]) => (s = runReducer(s, event));
  ev({ type: "event", event: { event: "run_started", data: { run: { ...run, status: "running" }, user_message: { ...answer, id: "u1", role: "user", provider: null } } } });
  ev({ type: "event", event: { event: "tool_call", data: { step: 1, id: "c1", name: "read_text", arguments: {} } } });
  ev({ type: "event", event: { event: "tool_result", data: { step: 1, id: "c1", name: "read_text", preview: "{}", duplicate: false, duration_ms: 640 } } });
  ev({ type: "event", event: { event: "tool_call", data: { step: 1, id: "c2", name: "zoom_and_read", arguments: { x: 0.2, y: 0.1, w: 0.5, h: 0.1 } } } });
  ev({ type: "event", event: { event: "tool_error", data: { step: 1, id: "c2", name: "zoom_and_read", code: "invalid_arguments", message: "too small", duration_ms: 3 } } });
  ev({ type: "event", event: { event: "tool_call", data: { step: 2, id: "c3", name: "compute", arguments: { operation: "sum", values: ["1", "2"] } } } });
  return s;
}

describe("AgentControls", () => {
  it("disables Agent with a localized explanation when no model is configured", () => {
    renderWithLocale(
      <AgentControls mode="ask" onMode={() => {}} allowWrite={false} onAllowWrite={() => {}} agentMode="unavailable" />,
      "ar",
    );
    const agent = screen.getByRole("radio", { name: /الوكيل/ });
    expect(agent).toBeDisabled();
    expect(agent).toHaveAccessibleDescription(/نموذج محلي/);
    expect(screen.getByText("AVA_AGENT_PROVIDER=ollama")).toHaveAttribute("dir", "ltr");
    expect(screen.queryByRole("switch")).toBeNull();
  });

  it("switches mode and exposes the write permission, off by default", () => {
    const onMode = vi.fn();
    const onWrite = vi.fn();
    const { rerender } = renderWithLocale(
      <AgentControls mode="ask" onMode={onMode} allowWrite={false} onAllowWrite={onWrite} agentMode="live" />,
    );
    fireEvent.click(screen.getByRole("radio", { name: /Agent/ }));
    expect(onMode).toHaveBeenCalledWith("agent");
    rerender(<AgentControls mode="agent" onMode={onMode} allowWrite={false} onAllowWrite={onWrite} agentMode="live" />);
    const sw = screen.getByRole("switch", { name: "Allow changes: tags & title" });
    expect(sw).not.toBeChecked();
    expect(sw).toHaveAccessibleDescription("The agent can read and analyse, but changes nothing.");
    fireEvent.click(sw);
    expect(onWrite).toHaveBeenCalledWith(true);
  });
});

describe("AgentTrace", () => {
  it("renders one detent per tool call with localized labels, status and mono args", () => {
    const onCancel = vi.fn();
    renderWithLocale(<AgentTrace state={liveState()} onCancel={onCancel} />, "ar");
    const items = screen.getAllByTestId("detent");
    expect(items.map((li) => li.getAttribute("data-status"))).toEqual(["done", "error", "running"]);
    expect(items[0]).toHaveTextContent("قراءة النص");
    expect(items[0]).toHaveTextContent("640 ms");
    expect(items[1]).toHaveTextContent("too small");
    expect(items[1].querySelector("bdi[dir=ltr]")).toHaveTextContent("x 0.20 · y 0.10 · 0.50×0.10");
    expect(items[2]).toHaveTextContent("sum(1, 2)");
    expect(screen.getByRole("list", { name: "خطوات الوكيل" })).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "إلغاء التشغيل" }));
    expect(onCancel).toHaveBeenCalled();
  });

  it("hides cancel once settled", () => {
    const s = runReducer(liveState(), { type: "cancel" });
    renderWithLocale(<AgentTrace state={s} onCancel={() => {}} />);
    expect(screen.queryByTestId("agent-cancel")).toBeNull();
    expect(screen.getByTestId("agent-phase")).toHaveTextContent("Cancelled");
  });
});

describe("AgentStamp", () => {
  it("shows AGENT · model · tools · duration with Western digits in Arabic", () => {
    renderWithLocale(<AgentStamp message={answer} run={run} />, "ar");
    const stamp = screen.getByTestId("agent-stamp");
    expect(stamp).toHaveTextContent("وكيل");
    expect(stamp).toHaveTextContent("qwen2.5:7b");
    expect(stamp).toHaveTextContent("3 أدوات");
    expect(stamp).toHaveTextContent("3.2 s");
  });

  it("degrades to the message provenance without a run", () => {
    renderWithLocale(<AgentStamp message={answer} run={null} />);
    const stamp = screen.getByTestId("agent-stamp");
    expect(stamp).toHaveTextContent("Agent");
    expect(stamp).toHaveTextContent("qwen2.5:7b");
    expect(stamp).not.toHaveTextContent("tools");
  });
});
