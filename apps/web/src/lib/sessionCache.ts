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

/** Drop the entry; the caller owns (and revokes) the object URL. */
export function takeSession(id: string): Entry | undefined {
  const e = cache.get(id);
  cache.delete(id);
  return e;
}
