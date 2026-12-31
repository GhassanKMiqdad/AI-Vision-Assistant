import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { uploadSession, type UploadProgress } from "./uploadSession";

/** A scripted XMLHttpRequest: the test decides which progress events the "network" reports. */
class FakeXHR {
  static last: FakeXHR;
  upload: { onprogress: ((e: ProgressEvent) => void) | null; onload: (() => void) | null } = { onprogress: null, onload: null };
  onload: (() => void) | null = null;
  onerror: (() => void) | null = null;
  onabort: (() => void) | null = null;
  status = 0;
  responseText = "";
  responseType = "";
  withCredentials = false;
  headers: Record<string, string> = {};
  method = "";
  url = "";
  aborted = false;
  constructor() {
    FakeXHR.last = this;
  }
  open(m: string, u: string) {
    this.method = m;
    this.url = u;
  }
  setRequestHeader(k: string, v: string) {
    this.headers[k.toLowerCase()] = v;
  }
  send() {}
  abort() {
    this.aborted = true;
    this.onabort?.();
  }
  getAllResponseHeaders() {
    return "content-type: application/json\r\n";
  }
  progress(loaded: number, total: number, lengthComputable = true) {
    this.upload.onprogress?.({ loaded, total, lengthComputable } as ProgressEvent);
  }
  respond(status: number, body: unknown) {
    this.status = status;
    this.responseText = JSON.stringify(body);
    this.onload?.();
  }
}

const original = globalThis.XMLHttpRequest;
beforeEach(() => {
  globalThis.XMLHttpRequest = FakeXHR as unknown as typeof XMLHttpRequest;
});
afterEach(() => {
  globalThis.XMLHttpRequest = original;
});

describe("uploadSession", () => {
  it("reports only the bytes the browser says it sent, with the CSRF and client headers", async () => {
    const seen: UploadProgress[] = [];
    const p = uploadSession(new File(["x".repeat(1000)], "a.jpg", { type: "image/jpeg" }), { onProgress: (e) => seen.push(e) });
    const xhr = FakeXHR.last;
    expect(xhr.method).toBe("POST");
    expect(xhr.url).toBe("/api/v1/sessions");
    expect(xhr.headers["x-ava-csrf"]).toBe("1");
    expect(xhr.headers["x-ava-client"]).toBe("web");
    expect(xhr.withCredentials).toBe(true);
    xhr.progress(250, 1000);
    xhr.progress(0, 0, false);
    xhr.progress(1000, 1000);
    xhr.respond(201, { id: "s1" });
    await expect(p).resolves.toMatchObject({ id: "s1" });
    expect(seen).toEqual([
      { loaded: 250, total: 1000, sent: false },
      { loaded: 0, total: null, sent: false },
      { loaded: 1000, total: 1000, sent: true },
    ]);
  });

  it("cancels through the abort signal", async () => {
    const ctrl = new AbortController();
    const p = uploadSession(new Blob(["x"]), { signal: ctrl.signal });
    ctrl.abort();
    await expect(p).rejects.toMatchObject({ code: "aborted" });
    expect(FakeXHR.last.aborted).toBe(true);
  });

  it("maps error envelopes, including PDF processing limits", async () => {
    const p = uploadSession(new Blob(["x"]));
    FakeXHR.last.respond(422, { error: { code: "invalid_image", message: "m", details: { limit: "total_pixels" }, request_id: "r1" } });
    await expect(p).rejects.toMatchObject({ code: "invalid_image", details: { limit: "total_pixels" }, requestId: "r1" });
  });

  it("network failures are reported as such", async () => {
    const p = uploadSession(new Blob(["x"]));
    FakeXHR.last.onerror?.();
    await expect(p).rejects.toMatchObject({ code: "network_error" });
    vi.restoreAllMocks();
  });
});
