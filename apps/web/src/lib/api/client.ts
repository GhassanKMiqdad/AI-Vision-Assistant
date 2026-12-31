import type { ErrorBody, ErrorCode } from "./types";

/** Client-side failure codes that never come from the server. */
export type ClientErrorCode = "network_error" | "aborted" | "stream_interrupted" | "unknown";
export type AnyErrorCode = ErrorCode | ClientErrorCode;

const KNOWN_CODES: ReadonlySet<string> = new Set<ErrorCode>([
  "bad_request",
  "unauthorized",
  "forbidden",
  "not_found",
  "conflict",
  "file_too_large",
  "unsupported_media_type",
  "validation_error",
  "invalid_image",
  "rate_limited",
  "provider_error",
  "provider_unavailable",
  "provider_timeout",
  "internal_error",
  "incomplete_media",
]);

const STATUS_FALLBACK: Record<number, ErrorCode> = {
  400: "bad_request",
  401: "unauthorized",
  403: "forbidden",
  404: "not_found",
  409: "conflict",
  413: "file_too_large",
  415: "unsupported_media_type",
  422: "validation_error",
  429: "rate_limited",
  502: "provider_error",
  503: "provider_unavailable",
  504: "provider_timeout",
};

export class ApiError extends Error {
  readonly status: number;
  readonly code: AnyErrorCode;
  readonly details: Record<string, unknown> | null;
  readonly requestId: string | null;
  /** Seconds, from `Retry-After` on 429. */
  readonly retryAfter: number | null;

  constructor(init: {
    status: number;
    code: AnyErrorCode;
    message: string;
    details?: Record<string, unknown> | null;
    requestId?: string | null;
    retryAfter?: number | null;
  }) {
    super(init.message);
    this.name = "ApiError";
    this.status = init.status;
    this.code = init.code;
    this.details = init.details ?? null;
    this.requestId = init.requestId ?? null;
    this.retryAfter = init.retryAfter ?? null;
  }
}

export function isApiError(e: unknown): e is ApiError {
  return e instanceof ApiError;
}

export function codeForStatus(status: number): AnyErrorCode {
  if (STATUS_FALLBACK[status]) return STATUS_FALLBACK[status];
  if (status >= 500) return "internal_error";
  return "unknown";
}

/** Parse the `{ error: ErrorBody }` envelope, tolerating anything else. */
export async function errorFromResponse(res: Response): Promise<ApiError> {
  let body: Partial<ErrorBody> | null = null;
  try {
    const json: unknown = await res.json();
    if (json && typeof json === "object" && "error" in json) {
      const err = (json as { error: unknown }).error;
      if (err && typeof err === "object") body = err as Partial<ErrorBody>;
    }
  } catch {
    body = null;
  }
  const code: AnyErrorCode =
    body?.code && KNOWN_CODES.has(body.code) ? (body.code as ErrorCode) : codeForStatus(res.status);
  const retryHeader = res.headers.get("Retry-After");
  const retryAfter = retryHeader && /^\d+$/.test(retryHeader) ? Number(retryHeader) : null;
  return new ApiError({
    status: res.status,
    code,
    message: body?.message ?? res.statusText ?? "Request failed",
    details: (body?.details as Record<string, unknown> | null | undefined) ?? null,
    requestId: body?.request_id ?? res.headers.get("X-Request-ID"),
    retryAfter,
  });
}

export type QueryValue = string | number | boolean | null | undefined;

export interface RequestOptions {
  method?: "GET" | "POST" | "PATCH" | "PUT" | "DELETE";
  query?: Record<string, QueryValue>;
  /** Plain objects are sent as JSON; FormData is sent as multipart. */
  body?: unknown;
  signal?: AbortSignal;
  /** Return the raw Response (downloads, blobs, event streams). */
  raw?: boolean;
  /** Override the Accept header (default application/json). */
  accept?: string;
  /** Internal: set to false to skip the refresh-and-retry dance. */
  retryOn401?: boolean;
}

export const API_BASE = "/api/v1";
const SAFE_METHODS = new Set(["GET", "HEAD", "OPTIONS"]);
/** These endpoints must never trigger a refresh loop. */
const NO_REFRESH_PATHS = ["/auth/login", "/auth/register", "/auth/refresh", "/auth/logout", "/auth/password-reset"];

type Listener = () => void;
const unauthenticatedListeners = new Set<Listener>();
/** Called when a request is still 401 after a refresh attempt (session is gone). */
export function onUnauthenticated(fn: Listener): () => void {
  unauthenticatedListeners.add(fn);
  return () => unauthenticatedListeners.delete(fn);
}

export function buildUrl(path: string, query?: Record<string, QueryValue>): string {
  const qs = new URLSearchParams();
  if (query) {
    for (const [k, v] of Object.entries(query)) {
      if (v === undefined || v === null || v === "") continue;
      qs.set(k, String(v));
    }
  }
  const s = qs.toString();
  return `${API_BASE}${path}${s ? `?${s}` : ""}`;
}

export function buildHeaders(method: string, body: unknown): Headers {
  const headers = new Headers({ "X-AVA-Client": "web", Accept: "application/json" });
  if (!SAFE_METHODS.has(method)) headers.set("X-AVA-CSRF", "1");
  if (body !== undefined && !(body instanceof FormData)) headers.set("Content-Type", "application/json");
  return headers;
}

let refreshInFlight: Promise<boolean> | null = null;

/** POST /auth/refresh once; concurrent 401s share the same attempt. */
export function refreshSession(): Promise<boolean> {
  if (!refreshInFlight) {
    refreshInFlight = (async () => {
      try {
        const res = await fetch(buildUrl("/auth/refresh"), {
          method: "POST",
          credentials: "include",
          headers: buildHeaders("POST", undefined),
        });
        return res.ok;
      } catch {
        return false;
      } finally {
        // Callers already awaiting keep this promise; the next expiry tries again.
        refreshInFlight = null;
      }
    })();
  }
  return refreshInFlight;
}

export async function request<T>(path: string, opts: RequestOptions = {}): Promise<T> {
  const method = opts.method ?? "GET";
  const init: RequestInit = {
    method,
    credentials: "include",
    headers: buildHeaders(method, opts.body),
    signal: opts.signal,
  };
  if (opts.accept) (init.headers as Headers).set("Accept", opts.accept);
  if (opts.body !== undefined) {
    init.body = opts.body instanceof FormData ? opts.body : JSON.stringify(opts.body);
  }

  let res: Response;
  try {
    res = await fetch(buildUrl(path, opts.query), init);
  } catch (e) {
    if (e instanceof DOMException && e.name === "AbortError") {
      throw new ApiError({ status: 0, code: "aborted", message: "Request aborted" });
    }
    throw new ApiError({ status: 0, code: "network_error", message: "Network unreachable" });
  }

  const retry = opts.retryOn401 !== false && !NO_REFRESH_PATHS.some((p) => path.startsWith(p));
  if (res.status === 401 && retry) {
    const refreshed = await refreshSession();
    if (refreshed) return request<T>(path, { ...opts, retryOn401: false });
    unauthenticatedListeners.forEach((fn) => fn());
    throw await errorFromResponse(res);
  }
  if (res.status === 401 && opts.retryOn401 === false && !NO_REFRESH_PATHS.some((p) => path.startsWith(p))) {
    unauthenticatedListeners.forEach((fn) => fn());
  }

  if (!res.ok) throw await errorFromResponse(res);
  if (opts.raw) return res as unknown as T;
  if (res.status === 204) return undefined as T;
  const text = await res.text();
  return (text ? JSON.parse(text) : undefined) as T;
}
