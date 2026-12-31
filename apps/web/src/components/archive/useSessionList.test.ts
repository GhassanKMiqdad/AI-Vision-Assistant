import { act, renderHook, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ListSessionsQuery, Page, SessionSummary } from "@/lib/api/types";
import { api } from "@/lib/api/endpoints";
import { emitSessionEvent } from "@/lib/sessionEvents";
import { useSessionList, type ListFilters } from "./useSessionList";

/**
 * R03: listSessions is replaced by deferred responses the test resolves in any order,
 * so slow first pages and "load more" pages can arrive after the filters changed.
 */
interface Call {
  query: ListSessionsQuery;
  signal?: AbortSignal;
  resolve: (p: Page<SessionSummary>) => Promise<void>;
}
let calls: Call[] = [];

const row = (id: string, over: Partial<SessionSummary> = {}): SessionSummary => ({
  id,
  title: id,
  pinned: false,
  tags: [],
  source_kind: "image",
  preview_url: `/api/v1/sessions/${id}/image`,
  snippet: null,
  analysis_count: 0,
  message_count: 0,
  created_at: "2026-11-28T09:30:00Z",
  updated_at: "2026-11-28T09:30:00Z",
  ...over,
});
const page = (ids: string[], next: string | null = null, over: Partial<SessionSummary> = {}): Page<SessionSummary> => ({
  items: ids.map((id) => row(id, over)),
  next_cursor: next,
});

beforeEach(() => {
  calls = [];
  vi.spyOn(api, "listSessions").mockImplementation(
    (query: ListSessionsQuery = {}, signal?: AbortSignal) =>
      new Promise((res) => {
        calls.push({
          query,
          signal,
          resolve: async (p) => {
            await act(async () => {
              res(p);
              await Promise.resolve();
            });
          },
        });
      }),
  );
});
afterEach(() => vi.restoreAllMocks());

const F = (over: Partial<ListFilters> = {}): ListFilters => ({ q: "", pinned: false, tag: null, ...over });

describe("useSessionList (R03)", () => {
  it("ignores a slow first page that arrives after the query changed", async () => {
    const { result, rerender } = renderHook((f: ListFilters) => useSessionList(f), { initialProps: F({ q: "old" }) });
    rerender(F({ q: "new" }));
    expect(calls.map((c) => c.query.q)).toEqual(["old", "new"]);
    expect(calls[0].signal?.aborted).toBe(true);
    // Reordered: the new answer first, then the stale one.
    await calls[1].resolve(page(["n1"]));
    await calls[0].resolve(page(["o1", "o2"]));
    expect(result.current.items.map((s) => s.id)).toEqual(["n1"]);
    expect(result.current.status).toBe("ready");
  });

  it("never lets an old 'load more' page enter results for new filters", async () => {
    const { result, rerender } = renderHook((f: ListFilters) => useSessionList(f, 2), { initialProps: F() });
    await calls[0].resolve(page(["a", "b"], "2"));
    let more!: Promise<number | null>;
    act(() => {
      more = result.current.loadMore();
    });
    expect(calls[1].query.cursor).toBe("2");
    expect(calls[1].query.pinned).toBeUndefined();
    // The filter changes while page 2 of the unfiltered list is still in flight.
    rerender(F({ pinned: true }));
    expect(calls[2].query.pinned).toBe(true);
    expect(calls[2].query.cursor).toBeUndefined();
    await calls[2].resolve(page(["p1"], null, { pinned: true }));
    await calls[1].resolve(page(["c", "d"], "4"));
    await act(async () => {
      await more;
    });
    expect(result.current.items.map((s) => s.id)).toEqual(["p1"]);
    expect(result.current.cursor).toBeNull();
  });

  it("resets the cursor on a filter change and snapshots the filters per request", async () => {
    const { result, rerender } = renderHook((f: ListFilters) => useSessionList(f, 2), { initialProps: F({ tag: "x" }) });
    await calls[0].resolve(page(["a", "b"], "2"));
    expect(result.current.cursor).toBe("2");
    rerender(F({ tag: "y" }));
    expect(result.current.cursor).toBeNull();
    await calls[1].resolve(page(["c"], "1"));
    act(() => {
      void result.current.loadMore();
    });
    expect(calls[2].query).toMatchObject({ tag: "y", cursor: "1" });
  });

  it("deduplicates rows that appear on two pages", async () => {
    const { result } = renderHook(() => useSessionList(F(), 2));
    await calls[0].resolve(page(["a", "b"], "2"));
    act(() => {
      void result.current.loadMore();
    });
    // A new session pushed "b" onto page 2.
    await calls[1].resolve(page(["b", "c"]));
    expect(result.current.items.map((s) => s.id)).toEqual(["a", "b", "c"]);
  });

  it("reflects deletes, renames and pins made on the session screen", async () => {
    const { result } = renderHook(() => useSessionList(F()));
    await calls[0].resolve(page(["a", "b", "c"]));
    act(() => emitSessionEvent({ type: "deleted", id: "b" }));
    act(() => emitSessionEvent({ type: "updated", summary: row("a", { title: "Renamed", pinned: true }) }));
    expect(result.current.items.map((s) => [s.id, s.title, s.pinned])).toEqual([
      ["a", "Renamed", true],
      ["c", "c", false],
    ]);
  });

  it("drops a row that is unpinned while the Pinned filter is active", async () => {
    const { result } = renderHook(() => useSessionList(F({ pinned: true })));
    await calls[0].resolve(page(["a", "b"], null, { pinned: true }));
    act(() => emitSessionEvent({ type: "updated", summary: row("a", { pinned: false }) }));
    await waitFor(() => expect(result.current.items.map((s) => s.id)).toEqual(["b"]));
  });

  it("retry starts a new generation and aborts the previous request", async () => {
    const { result } = renderHook(() => useSessionList(F()));
    expect(result.current.status).toBe("loading");
    act(() => result.current.retry());
    expect(calls).toHaveLength(2);
    expect(calls[0].signal?.aborted).toBe(true);
    await calls[1].resolve(page(["a"]));
    expect(result.current.items.map((s) => s.id)).toEqual(["a"]);
  });
});
