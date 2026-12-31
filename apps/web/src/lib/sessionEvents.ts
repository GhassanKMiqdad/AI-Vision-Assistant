import type { SessionSummary } from "./api/types";

/**
 * Mutations made on one screen (session detail, agent tools) that other mounted
 * lists must reflect: the archive and the workspace's recent list subscribe.
 */
export type SessionEvent =
  | { type: "updated"; summary: SessionSummary }
  | { type: "deleted"; id: string }
  | { type: "created"; summary: SessionSummary };

type Listener = (e: SessionEvent) => void;
const listeners = new Set<Listener>();

export function emitSessionEvent(e: SessionEvent): void {
  listeners.forEach((l) => l(e));
}

export function onSessionEvent(fn: Listener): () => void {
  listeners.add(fn);
  return () => {
    listeners.delete(fn);
  };
}
