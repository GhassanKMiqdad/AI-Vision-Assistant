import type { ProviderStatus } from "./api/types";

/**
 * What a provider can honestly be said to be, combining its configured `mode` with
 * `verified` (null = configured, not yet verified; false = the latest check failed).
 * A "live" mode is only called live once it has been verified.
 */
export type ProviderHealth = "live" | "unverified" | "unreachable" | "basic" | "demo" | "unavailable";

export function providerHealth(p: ProviderStatus | null | undefined): ProviderHealth | null {
  if (!p) return null;
  if (p.mode !== "live") return p.mode;
  if (p.verified === true) return "live";
  return p.verified === false ? "unreachable" : "unverified";
}
