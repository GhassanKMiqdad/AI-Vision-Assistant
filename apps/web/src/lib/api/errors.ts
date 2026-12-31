import type { Dictionary } from "@/i18n/dictionaries";
import { fmt } from "@/i18n/format";
import { isApiError, type AnyErrorCode } from "./client";

/** Map any thrown value to a localised, human sentence. */
export function errorMessage(t: Dictionary, e: unknown): string {
  const code: AnyErrorCode = isApiError(e) ? e.code : "unknown";
  // PDF/image processing limits (422 invalid_image, details.limit) get their own sentence.
  if (isApiError(e) && e.code === "invalid_image") {
    const limit = e.details && typeof e.details === "object" ? (e.details as Record<string, unknown>).limit : undefined;
    const specific = typeof limit === "string" ? (t.errors.imageLimits as Record<string, string>)[limit] : undefined;
    if (specific) return specific;
  }
  const base = (t.errors as unknown as Record<string, string>)[code] ?? t.errors.unknown;
  if (isApiError(e) && e.code === "rate_limited" && e.retryAfter) {
    return `${base} ${fmt(t.errors.retryAfter, { s: e.retryAfter })}`;
  }
  return base;
}

export function errorReference(t: Dictionary, e: unknown): string | null {
  return isApiError(e) && e.requestId ? fmt(t.errors.reference, { id: e.requestId }) : null;
}
