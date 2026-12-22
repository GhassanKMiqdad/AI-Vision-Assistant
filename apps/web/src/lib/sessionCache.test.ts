import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { SessionDetail } from "./api/types";
import { MAX_BYTES, MAX_ENTRIES, cacheStats, clearSessionCache, peekSession, primeSession, setCacheOwner } from "./sessionCache";

/** R08 (client): the only image cache is byte-bounded and belongs to one identity. */
const detail = (id: string) => ({ id }) as SessionDetail;
let revoked: string[] = [];

beforeEach(() => {
  revoked = [];
  URL.revokeObjectURL = vi.fn((u: string) => void revoked.push(u));
  setCacheOwner("user-a");
});
afterEach(() => {
  clearSessionCache();
  setCacheOwner(null);
});

describe("sessionCache (R08)", () => {
  it("evicts (and revokes) the oldest entries once the byte budget is exceeded", () => {
    const big = Math.floor(MAX_BYTES / 2) + 1;
    primeSession(detail("a"), "blob:a", big);
    primeSession(detail("b"), "blob:b", big);
    expect(cacheStats().bytes).toBeLessThanOrEqual(MAX_BYTES);
    expect(peekSession("a")).toBeUndefined();
    expect(peekSession("b")?.objectUrl).toBe("blob:b");
    expect(revoked).toEqual(["blob:a"]);
  });

  it("caps the number of entries", () => {
    for (let i = 0; i < MAX_ENTRIES + 3; i++) primeSession(detail(`s${i}`), `blob:${i}`, 10);
    expect(cacheStats().entries).toBe(MAX_ENTRIES);
    expect(revoked).toEqual(["blob:0", "blob:1", "blob:2"]);
  });

  it("never keeps a single file larger than the budget", () => {
    primeSession(detail("huge"), "blob:huge", MAX_BYTES + 1);
    expect(peekSession("huge")?.objectUrl).toBeNull();
    expect(revoked).toEqual(["blob:huge"]);
    expect(cacheStats().bytes).toBe(0);
  });

  it("is cleared when another identity signs in, or on sign-out", () => {
    primeSession(detail("a"), "blob:a", 10);
    setCacheOwner("user-b");
    expect(cacheStats()).toEqual({ entries: 0, bytes: 0, owner: "user-b" });
    primeSession(detail("b"), "blob:b", 10);
    setCacheOwner(null);
    expect(cacheStats().entries).toBe(0);
    expect(revoked).toEqual(["blob:a", "blob:b"]);
  });
});
