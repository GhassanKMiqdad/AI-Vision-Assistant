import type { SessionDetail } from "./api/types";

/**
 * Hand-off between the workspace and the session screen: the freshly created
 * session and a local object URL of the image, so the session renders in the
 * same commit as the navigation and the image can morph in place.
 */
interface Entry {
  detail: SessionDetail;
  objectUrl: string | null;
}

const cache = new Map<string, Entry>();

export function primeSession(detail: SessionDetail, objectUrl: string | null): void {
  cache.set(detail.id, { detail, objectUrl });
}

export function peekSession(id: string): Entry | undefined {
  return cache.get(id);
}

export function forgetSession(id: string): void {
  const e = cache.get(id);
  if (e?.objectUrl) {
    // Give the image element time to switch to the server preview first.
    window.setTimeout(() => URL.revokeObjectURL(e.objectUrl as string), 30_000);
  }
  cache.delete(id);
}
