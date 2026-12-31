import { ApiError, buildHeaders, buildUrl, errorFromResponse, refreshSession } from "./client";
import type { Language, SessionDetail } from "./types";

/**
 * Real upload progress: bytes the browser has handed to the network, as reported by
 * `XMLHttpRequest.upload.onprogress`. `total` is null when the browser can't say
 * (lengthComputable = false); the UI then shows an indeterminate state, never a guess.
 */
export interface UploadProgress {
  loaded: number;
  total: number | null;
  /** All bytes were sent; the server is validating and storing the file. */
  sent: boolean;
}

export interface UploadOptions {
  title?: string;
  language?: Language;
  filename?: string;
  signal?: AbortSignal;
  onProgress?: (p: UploadProgress) => void;
}

function send(file: File | Blob, opts: UploadOptions): Promise<{ status: number; response: Response }> {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    const form = new FormData();
    const name = opts.filename ?? (file instanceof File ? file.name : "capture.jpg");
    form.append("file", file, name);
    if (opts.title) form.append("title", opts.title);
    if (opts.language) form.append("language", opts.language);

    xhr.open("POST", buildUrl("/sessions"));
    xhr.withCredentials = true;
    buildHeaders("POST", form).forEach((v, k) => xhr.setRequestHeader(k, v));
    xhr.responseType = "text";

    xhr.upload.onprogress = (e) => {
      opts.onProgress?.({
        loaded: e.loaded,
        total: e.lengthComputable ? e.total : null,
        sent: e.lengthComputable && e.loaded >= e.total,
      });
    };
    xhr.upload.onload = () => {
      const total = file.size;
      opts.onProgress?.({ loaded: total, total, sent: true });
    };
    xhr.onload = () => {
      const headers = new Headers();
      xhr
        .getAllResponseHeaders()
        .trim()
        .split(/[\r\n]+/)
        .forEach((line) => {
          const i = line.indexOf(":");
          if (i > 0) headers.set(line.slice(0, i).trim(), line.slice(i + 1).trim());
        });
      const body = xhr.status === 204 ? null : xhr.responseText;
      resolve({ status: xhr.status, response: new Response(body, { status: xhr.status, headers }) });
    };
    xhr.onerror = () => reject(new ApiError({ status: 0, code: "network_error", message: "Network unreachable" }));
    xhr.onabort = () => reject(new ApiError({ status: 0, code: "aborted", message: "Upload cancelled" }));

    if (opts.signal) {
      if (opts.signal.aborted) {
        reject(new ApiError({ status: 0, code: "aborted", message: "Upload cancelled" }));
        return;
      }
      opts.signal.addEventListener("abort", () => xhr.abort(), { once: true });
    }
    xhr.send(form);
  });
}

/** POST /sessions with real byte progress and cancellation; refreshes an expired session once. */
export async function uploadSession(file: File | Blob, opts: UploadOptions = {}): Promise<SessionDetail> {
  let { status, response } = await send(file, opts);
  if (status === 401 && (await refreshSession())) {
    opts.onProgress?.({ loaded: 0, total: file.size, sent: false });
    ({ status, response } = await send(file, opts));
  }
  if (status < 200 || status >= 300) throw await errorFromResponse(response);
  return (await response.json()) as SessionDetail;
}
