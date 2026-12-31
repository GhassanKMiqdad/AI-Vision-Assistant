import { screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { renderWithLocale } from "@/test/render";
import { analysis } from "@/test/fixtures";
import type { Message } from "@/lib/api/types";
import { Interview } from "./Interview";

vi.mock("@/lib/prefs", () => ({ useReducedMotion: () => true, usePrefs: () => [{}, () => {}] }));

const msg = (over: Partial<Message>): Message => ({
  id: "m",
  session_id: "s1",
  role: "user",
  content: "What is this?",
  provider: null,
  status: "completed",
  error: null,
  created_at: "2026-11-28T09:30:00Z",
  grounding_analysis_id: null,
  ...over,
});

function setup(grounding: string | null) {
  const a = analysis({ id: "an-1" });
  return renderWithLocale(
    <Interview
      sessionId="s1"
      analyses={[a]}
      onShowPlate={() => {}}
      messages={[
        msg({ id: "u1" }),
        msg({ id: "a1", role: "assistant", content: "A café.", provider: { provider: "ollama", model: "m", mode: "live" }, grounding_analysis_id: grounding }),
      ]}
      onExchange={() => {}}
      maxChars={2000}
      agentMode="unavailable"
    />,
  );
}

describe("Interview answers", () => {
  it("links the grounding analysis only when the server recorded one", () => {
    setup("an-1");
    expect(screen.getByTestId("grounding-link")).toHaveTextContent("Based on PL. 01 · Describe");
  });

  it("never infers grounding for older answers", () => {
    setup(null);
    expect(screen.queryByTestId("grounding-link")).toBeNull();
  });

  it("offers copy and read-aloud next to each answer, and an answer-language choice", () => {
    setup(null);
    expect(screen.getByTestId("answer-actions")).toBeInTheDocument();
    expect(screen.getByTestId("answer-language")).toHaveValue("en");
  });
});
