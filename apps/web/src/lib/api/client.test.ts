import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError, onUnauthenticated, request } from "./client";
import { errorMessage } from "./errors";
import { getDictionary } from "@/i18n/dictionaries";

function jsonResponse(status: number, body: unknown, headers: Record<string, string> = {}) {
  return new Response(body === undefined ? null : JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}
const envelope = (code: string, message = code) => ({ error: { code, message, details: null, request_id: "req-1" } });

describe("api client", () => {
  const fetchMock = vi.fn();
  beforeEach(() => {
    fetchMock.mockReset();
    vi.stubGlobal("fetch", fetchMock);
  });
  afterEach(() => vi.unstubAllGlobals());

  it("sends the web client header, cookies, and CSRF only on unsafe methods", async () => {
    fetchMock.mockImplementation(async () => jsonResponse(200, { ok: true }));
    await request("/sessions");
    await request("/sessions/1", { method: "PATCH", body: { pinned: true } });
    const [getUrl, getInit] = fetchMock.mock.calls[0];
    const [, patchInit] = fetchMock.mock.calls[1];
    expect(getUrl).toBe("/api/v1/sessions");
    expect(getInit.credentials).toBe("include");
    expect(new Headers(getInit.headers).get("X-AVA-Client")).toBe("web");
    expect(new Headers(getInit.headers).get("X-AVA-CSRF")).toBeNull();
    expect(new Headers(patchInit.headers).get("X-AVA-CSRF")).toBe("1");
    expect(new Headers(patchInit.headers).get("Content-Type")).toBe("application/json");
    expect(patchInit.body).toBe(JSON.stringify({ pinned: true }));
  });

  it("does not force a JSON content type on multipart uploads", async () => {
    fetchMock.mockResolvedValue(jsonResponse(201, { id: "s" }));
    const form = new FormData();
    form.append("file", new Blob(["x"]), "a.png");
    await request("/sessions", { method: "POST", body: form });
    const init = fetchMock.mock.calls[0][1];
    expect(new Headers(init.headers).get("Content-Type")).toBeNull();
    expect(init.body).toBe(form);
  });

  it("maps the error envelope to a typed ApiError", async () => {
    fetchMock.mockResolvedValue(jsonResponse(413, envelope("file_too_large", "Too big"), { "X-Request-ID": "req-1" }));
    const err = (await request("/sessions", { method: "POST", body: {} }).catch((e: unknown) => e)) as ApiError;
    expect(err).toBeInstanceOf(ApiError);
    expect(err).toMatchObject({ status: 413, code: "file_too_large", message: "Too big", requestId: "req-1" });
  });

  it("falls back to a status-derived code when the body is not an envelope", async () => {
    fetchMock.mockResolvedValue(new Response("<html>bad gateway</html>", { status: 504 }));
    const err = (await request("/x").catch((e: unknown) => e)) as ApiError;
    expect(err.code).toBe("provider_timeout");
  });

  it("reports network failures as network_error", async () => {
    fetchMock.mockRejectedValue(new TypeError("Failed to fetch"));
    const err = (await request("/x").catch((e: unknown) => e)) as ApiError;
    expect(err.code).toBe("network_error");
  });

  it("refreshes once on 401 and retries the original request", async () => {
    fetchMock
      .mockResolvedValueOnce(jsonResponse(401, envelope("unauthorized")))
      .mockResolvedValueOnce(jsonResponse(200, { user: {} }))
      .mockResolvedValueOnce(jsonResponse(200, { id: "me" }));
    const out = await request<{ id: string }>("/me");
    expect(out).toEqual({ id: "me" });
    expect(fetchMock.mock.calls.map((c) => c[0])).toEqual(["/api/v1/me", "/api/v1/auth/refresh", "/api/v1/me"]);
    expect(new Headers(fetchMock.mock.calls[1][1].headers).get("X-AVA-CSRF")).toBe("1");
  });

  it("shares one refresh between concurrent 401s", async () => {
    let refreshes = 0;
    fetchMock.mockImplementation(async (url: string) => {
      if (url === "/api/v1/auth/refresh") {
        refreshes += 1;
        return jsonResponse(200, {});
      }
      return refreshes === 0 ? jsonResponse(401, envelope("unauthorized")) : jsonResponse(200, { ok: url });
    });
    await Promise.all([request("/a"), request("/b")]);
    expect(refreshes).toBe(1);
  });

  it("gives up after a failed refresh and notifies listeners", async () => {
    const listener = vi.fn();
    const off = onUnauthenticated(listener);
    fetchMock
      .mockResolvedValueOnce(jsonResponse(401, envelope("unauthorized")))
      .mockResolvedValueOnce(jsonResponse(401, envelope("unauthorized")));
    const err = (await request("/sessions").catch((e: unknown) => e)) as ApiError;
    off();
    expect(err.code).toBe("unauthorized");
    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(listener).toHaveBeenCalledTimes(1);
  });

  it("never tries to refresh on the login endpoint", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(401, envelope("unauthorized")));
    await request("/auth/login", { method: "POST", body: {} }).catch(() => {});
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("returns undefined for 204", async () => {
    fetchMock.mockResolvedValue(new Response(null, { status: 204 }));
    await expect(request("/sessions/1", { method: "DELETE" })).resolves.toBeUndefined();
  });
});

describe("localised error messages", () => {
  it("uses the dictionary entry for each code, in both languages", () => {
    const err = new ApiError({ status: 503, code: "provider_unavailable", message: "x" });
    expect(errorMessage(getDictionary("en"), err)).toBe(getDictionary("en").errors.provider_unavailable);
    expect(errorMessage(getDictionary("ar"), err)).toBe(getDictionary("ar").errors.provider_unavailable);
  });

  it("adds Retry-After to rate limit messages", () => {
    const err = new ApiError({ status: 429, code: "rate_limited", message: "x", retryAfter: 30 });
    expect(errorMessage(getDictionary("en"), err)).toContain("30 seconds");
  });

  it("falls back to a generic message for unknown values", () => {
    expect(errorMessage(getDictionary("en"), new Error("boom"))).toBe(getDictionary("en").errors.unknown);
  });
});
