import type { SessionDetail } from "./api/types";

/**
 * Hand-off between the workspace and the session screen: the freshly created
 * session and a local object URL of the image, so the session renders in the
 * same commit as the navigation and the image can morph in place.
 *
 * This is the only client-side image cache. It is:
 *  - byte-bounded: object URLs pin their Blob in memory, so entries are evicted
 *    (and revoked) oldest-first once their bytes exceed MAX_BYTES or MAX_ENTRIES;
 *  - identity-scoped: entries belong to the signed-in user id and the whole cache is
 *    dropped on sign-out or when a different user signs in.
 */
interface Entry {
  detail: SessionDetail;
  objectUrl: string | null;
  bytes: number;
}

export const MAX_BYTES = 32 * 1024 * 1024;
export const MAX_ENTRIES = 4;

const cache = new Map<string, Entry>();
let owner: string | null = null;

function revoke(e: Entry) {
  if (e.objectUrl) URL.revokeObjectURL(e.objectUrl);
}

/** Bind the cache to a user; switching identity (or signing out with `null`) clears it. */
export function setCacheOwner(userId: string | null): void {
  if (userId === owner) return;
  clearSessionCache();
  owner = userId;
}

export function clearSessionCache(): void {
  cache.forEach(revoke);
  cache.clear();
}

export function cacheStats(): { entries: number; bytes: number; owner: string | null } {
  let bytes = 0;
  cache.forEach((e) => (bytes += e.bytes));
  return { entries: cache.size, bytes, owner };
}

export function primeSession(detail: SessionDetail, objectUrl: string | null, bytes = 0): void {
  const old = cache.get(detail.id);
  if (old && old.objectUrl !== objectUrl) revoke(old);
  cache.delete(detail.id);
  if (bytes > MAX_BYTES) {
    // Too large to keep: the session screen loads the server preview instead.
    if (objectUrl) URL.revokeObjectURL(objectUrl);
    cache.set(detail.id, { detail, objectUrl: null, bytes: 0 });
  } else {
    cache.set(detail.id, { detail, objectUrl, bytes });
  }
  let { bytes: total } = cacheStats();
  for (const [id, e] of cache) {
    if (total <= MAX_BYTES && cache.size <= MAX_ENTRIES) break;
    if (id === detail.id) continue;
    revoke(e);
    cache.delete(id);
    total -= e.bytes;
  }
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
