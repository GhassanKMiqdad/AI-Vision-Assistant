/**
 * Unsent composer drafts, per session, in sessionStorage (this tab only). They are
 * private client state and are wiped on sign-out (see privateState.ts).
 */
export const DRAFT_PREFIX = "ava.draft.";

export function readDraft(sessionId: string): string {
  try {
    return window.sessionStorage.getItem(DRAFT_PREFIX + sessionId) ?? "";
  } catch {
    return "";
  }
}

export function writeDraft(sessionId: string, text: string): void {
  try {
    if (text) window.sessionStorage.setItem(DRAFT_PREFIX + sessionId, text);
    else window.sessionStorage.removeItem(DRAFT_PREFIX + sessionId);
  } catch {
    /* storage blocked: the draft lives only in memory */
  }
}

export function clearDrafts(): void {
  try {
    const s = window.sessionStorage;
    const keys: string[] = [];
    for (let i = 0; i < s.length; i++) {
      const k = s.key(i);
      if (k?.startsWith(DRAFT_PREFIX)) keys.push(k);
    }
    keys.forEach((k) => s.removeItem(k));
  } catch {
    /* ignore */
  }
}
