"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { api } from "@/lib/api/endpoints";
import { isApiError } from "@/lib/api/client";
import type { SessionSummary } from "@/lib/api/types";
import { onSessionEvent } from "@/lib/sessionEvents";

export interface ListFilters {
  q: string;
  pinned: boolean;
  tag: string | null;
}

export type ListStatus = "loading" | "ready" | "error";

export interface SessionListState {
  status: ListStatus;
  items: SessionSummary[];
  cursor: string | null;
  error: unknown;
  loadingMore: boolean;
  moreError: unknown;
}

const INITIAL: SessionListState = {
  status: "loading",
  items: [],
  cursor: null,
  error: null,
  loadingMore: false,
  moreError: null,
};

/** Append without duplicates: a row that moved between pages appears once. */
export function mergeUnique(a: SessionSummary[], b: SessionSummary[]): SessionSummary[] {
  const seen = new Set(a.map((s) => s.id));
  const out = [...a];
  for (const s of b) {
    if (seen.has(s.id)) continue;
    seen.add(s.id);
    out.push(s);
  }
  return out;
}

/** Whether a (possibly just-mutated) row still belongs to the current filtered list. */
export function matchesFilters(s: SessionSummary, f: ListFilters): boolean {
  if (f.pinned && !s.pinned) return false;
  if (f.tag && !s.tags.includes(f.tag)) return false;
  return true;
}

/**
 * The archive list (R03). Every request carries a snapshot of the filters it was made
 * for and a generation number; a response is applied only if its generation is still
 * current. Changing the query or a filter aborts in-flight requests (first page and
 * "load more"), resets the cursor and starts a new generation, so an old page can never
 * enter new results. Mutations made elsewhere arrive as session events.
 */
export function useSessionList(filters: ListFilters, pageSize = 20) {
  const [state, setState] = useState<SessionListState>(INITIAL);
  const generation = useRef(0);
  const ctrl = useRef<AbortController | null>(null);
  const filtersRef = useRef(filters);
  const [attempt, setAttempt] = useState(0);
  const { q, pinned, tag } = filters;

  useEffect(() => {
    filtersRef.current = { q, pinned, tag };
    const gen = ++generation.current;
    ctrl.current?.abort();
    const c = new AbortController();
    ctrl.current = c;
    const snapshot = { q, pinned, tag };
    setState(INITIAL);
    api
      .listSessions(
        { q: snapshot.q || undefined, pinned: snapshot.pinned || undefined, tag: snapshot.tag ?? undefined, limit: pageSize },
        c.signal,
      )
      .then((page) => {
        if (gen !== generation.current || c.signal.aborted) return;
        setState({ ...INITIAL, status: "ready", items: mergeUnique([], page.items), cursor: page.next_cursor });
      })
      .catch((error: unknown) => {
        if (gen !== generation.current || c.signal.aborted) return;
        if (isApiError(error) && error.code === "aborted") return;
        setState({ ...INITIAL, status: "error", error });
      });
    return () => c.abort();
  }, [q, pinned, tag, pageSize, attempt]);

  const loadMore = useCallback(async (): Promise<number | null> => {
    const gen = generation.current;
    const cursor = state.cursor;
    if (state.status !== "ready" || !cursor || state.loadingMore) return null;
    const c = ctrl.current;
    const snapshot = filtersRef.current;
    setState((s) => ({ ...s, loadingMore: true, moreError: null }));
    try {
      const page = await api.listSessions(
        { q: snapshot.q || undefined, pinned: snapshot.pinned || undefined, tag: snapshot.tag ?? undefined, limit: pageSize, cursor },
        c?.signal,
      );
      if (gen !== generation.current || c?.signal.aborted) return null;
      setState((s) => ({ ...s, items: mergeUnique(s.items, page.items), cursor: page.next_cursor, loadingMore: false }));
      return mergeUnique(state.items, page.items).length;
    } catch (error) {
      if (gen !== generation.current || c?.signal.aborted) return null;
      setState((s) => ({ ...s, loadingMore: false, moreError: error }));
      return null;
    }
  }, [state.cursor, state.status, state.loadingMore, state.items, pageSize]);

  const retry = useCallback(() => setAttempt((a) => a + 1), []);

  /** Apply a local mutation (from this screen or another) to the visible rows. */
  const apply = useCallback((fn: (items: SessionSummary[]) => SessionSummary[]) => {
    setState((s) => (s.status === "ready" ? { ...s, items: fn(s.items) } : s));
  }, []);

  useEffect(
    () =>
      onSessionEvent((e) => {
        const f = filtersRef.current;
        if (e.type === "deleted") apply((items) => items.filter((x) => x.id !== e.id));
        else if (e.type === "updated")
          apply((items) =>
            items
              .map((x) => (x.id === e.summary.id ? { ...x, ...e.summary } : x))
              .filter((x) => x.id !== e.summary.id || matchesFilters(x, f)),
          );
      }),
    [apply],
  );

  return { ...state, loadMore, retry, apply };
}
