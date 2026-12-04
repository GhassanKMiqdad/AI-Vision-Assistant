import { describe, expect, it, vi } from "vitest";
import { fireEvent, screen } from "@testing-library/react";
import { renderWithLocale } from "@/test/render";
import { analysis } from "@/test/fixtures";
import { regionsFor } from "@/lib/regions";
import { Plate } from "./Plate";

vi.mock("@/lib/prefs", () => ({ useReducedMotion: () => true, usePrefs: () => [{}, () => {}] }));

describe("Plate", () => {
  it("renders the plate number, title, reading and numbered annotations", () => {
    renderWithLocale(<Plate analysis={analysis()} number={2} />);
    expect(screen.getByText("PL. 02")).toBeInTheDocument();
    expect(screen.getByRole("heading", { level: 2, name: "Scene reading" })).toBeInTheDocument();
    expect(screen.getByText("A café storefront at dusk.")).toBeInTheDocument();
    const items = screen.getByTestId("annotations").querySelectorAll("li");
    expect(items).toHaveLength(2);
    expect(items[0]).toHaveTextContent("Sign");
    expect(items[0]).toHaveTextContent("Located");
    expect(items[1]).toHaveTextContent("No location returned");
  });

  it("shows no stamp for live results, with provenance", () => {
    renderWithLocale(<Plate analysis={analysis()} number={1} />);
    expect(screen.queryByTestId("stamp-basic")).toBeNull();
    expect(screen.getByText(/ollama · qwen2\.5vl:7b · LIVE/)).toBeInTheDocument();
  });

  it("stamps BASIC results and explains them, in Arabic too", () => {
    const basic = analysis({ provider: { provider: "basic", model: null, mode: "basic" } }, { objects: [] });
    const { unmount } = renderWithLocale(<Plate analysis={basic} number={1} />);
    expect(screen.getByTestId("stamp-basic")).toHaveTextContent("Basic");
    expect(screen.getByText(/measured image report, not an AI description/)).toBeInTheDocument();
    unmount();
    renderWithLocale(<Plate analysis={basic} number={1} />, "ar");
    expect(screen.getByTestId("stamp-basic")).toHaveTextContent("أساسي");
  });

  it("stamps DEMO results", () => {
    renderWithLocale(<Plate analysis={analysis({ provider: { provider: "demo", model: null, mode: "demo" } })} number={1} />);
    expect(screen.getByTestId("stamp-demo")).toBeInTheDocument();
  });

  it("links located annotations to their region and leaves the rest inert", () => {
    const onActive = vi.fn();
    renderWithLocale(<Plate analysis={analysis()} number={1} onActive={onActive} />);
    const [located, unlocated] = screen.getByTestId("annotations").querySelectorAll("button");
    fireEvent.focus(located);
    expect(onActive).toHaveBeenLastCalledWith("o0");
    onActive.mockClear();
    fireEvent.focus(unlocated);
    fireEvent.click(unlocated);
    expect(onActive).not.toHaveBeenCalled();
  });

  it("shows a failure with a re-run action", () => {
    const onRerun = vi.fn();
    const failed = analysis({
      status: "failed",
      result: null,
      error: { code: "provider_timeout", message: "t", details: null, request_id: null },
    });
    renderWithLocale(<Plate analysis={failed} number={1} onRerun={onRerun} />);
    expect(screen.getByRole("alert")).toHaveTextContent("The model took too long to answer.");
    fireEvent.click(screen.getByRole("button", { name: "Run again" }));
    expect(onRerun).toHaveBeenCalled();
  });
});

describe("regions", () => {
  it("draws nothing when the model returned no boxes", () => {
    const a = analysis({}, {
      objects: [{ label: "Cat", confidence: 0.9, box: null, source: "vlm" }],
      text_blocks: [{ text: "Hi", confidence: 0.9, box: null, language: "en", line_index: 0 }],
    });
    expect(regionsFor(a)).toEqual([]);
  });

  it("only uses boxes that were returned, and ignores invalid ones", () => {
    const a = analysis({}, {
      objects: [
        { label: "A", confidence: 1, box: { x: 0.1, y: 0.1, w: 0.2, h: 0.2 }, source: "vlm" },
        { label: "B", confidence: 1, box: { x: 0.9, y: 0.9, w: 0.5, h: 0.5 }, source: "vlm" },
        { label: "C", confidence: 1, box: null, source: "vlm" },
      ],
      text_blocks: [{ text: "T", confidence: 1, box: { x: 0, y: 0, w: 1, h: 0.1 }, language: "en", line_index: 0 }],
    });
    expect(regionsFor(a).map((r) => r.id)).toEqual(["o0", "t0"]);
    expect(regionsFor(analysis({ status: "failed", result: null }))).toEqual([]);
  });
});
