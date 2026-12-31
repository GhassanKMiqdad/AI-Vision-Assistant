import { act, render } from "@testing-library/react";
import { Profiler } from "react";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { Iris } from "./Iris";

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["requestAnimationFrame", "cancelAnimationFrame", "performance"] });
});
afterEach(() => {
  vi.useRealTimers();
});

const blade = (c: HTMLElement) => c.querySelector("[data-part=blade] path")!.getAttribute("d");

test("the idle breath moves the blades without re-rendering React", () => {
  // Per-frame state updates kept React from finishing transitions on slow devices.
  const onRender = vi.fn();
  const { container } = render(
    <Profiler id="iris" onRender={onRender}>
      <Iris state="idle" />
    </Profiler>,
  );
  const before = blade(container);
  const renders = onRender.mock.calls.length;
  act(() => void vi.advanceTimersByTime(1500));
  expect(blade(container)).not.toBe(before);
  expect(onRender.mock.calls.length).toBe(renders);
});

test("a state change moves the aperture and draws the scan ring at its size", () => {
  const { container, rerender } = render(<Iris state="idle" />);
  const closed = blade(container);
  rerender(<Iris state="analysing" />);
  act(() => void vi.advanceTimersByTime(600));
  expect(blade(container)).not.toBe(closed);
  // R × (0.07 + 0.78 × aperture 0.72) × 0.78
  expect(Number(container.querySelector("[data-part=scan]")!.getAttribute("r"))).toBeCloseTo(49.26, 1);
});
