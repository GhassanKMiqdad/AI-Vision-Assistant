import { request, buildUrl } from "./client";
import type {
  AgentRun,
  AgentRunDetail,
  Analysis,
  AnalysisKind,
  AuthResponse,
  Capabilities,
  ExportFormat,
  Health,
  ImageVariant,
  Language,
  ListSessionsQuery,
  LoginRequest,
  MessageExchange,
  Page,
  PageImageVariant,
  RecoveryAccepted,
  RegisterRequest,
  SessionDetail,
  SessionSummary,
  UpdateSessionRequest,
  UpdateUserRequest,
  User,
} from "./types";

export const api = {
  // auth
  register: (body: RegisterRequest) => request<AuthResponse>("/auth/register", { method: "POST", body }),
  login: (body: LoginRequest) => request<AuthResponse>("/auth/login", { method: "POST", body }),
  logout: () => request<void>("/auth/logout", { method: "POST" }),
  me: (signal?: AbortSignal) => request<User>("/me", { signal }),
  updateMe: (body: UpdateUserRequest) => request<User>("/me", { method: "PATCH", body }),
  deleteMe: () => request<void>("/me", { method: "DELETE" }),

  // account recovery (v1.2). 202 bodies say how the mail was handled; never claim more.
  requestPasswordReset: (email: string) =>
    request<RecoveryAccepted>("/auth/password-reset/request", { method: "POST", body: { email } }),
  confirmPasswordReset: (token: string, password: string) =>
    request<void>("/auth/password-reset/confirm", { method: "POST", body: { token, password } }),
  requestEmailVerification: () => request<RecoveryAccepted>("/auth/email/verify/request", { method: "POST" }),
  confirmEmailVerification: (token: string) =>
    request<void>("/auth/email/verify/confirm", { method: "POST", body: { token } }),

  // system
  capabilities: (signal?: AbortSignal) => request<Capabilities>("/capabilities", { signal, retryOn401: false }),
  health: (signal?: AbortSignal) => request<Health>("/health", { signal, retryOn401: false }),

  // sessions
  createSession: (file: File | Blob, opts: { title?: string; language?: Language; filename?: string } = {}) => {
    const form = new FormData();
    const name = opts.filename ?? (file instanceof File ? file.name : "capture.jpg");
    form.append("file", file, name);
    if (opts.title) form.append("title", opts.title);
    if (opts.language) form.append("language", opts.language);
    return request<SessionDetail>("/sessions", { method: "POST", body: form });
  },
  listSessions: (query: ListSessionsQuery = {}, signal?: AbortSignal) =>
    request<Page<SessionSummary>>("/sessions", {
      signal,
      query: {
        q: query.q,
        pinned: query.pinned === undefined ? undefined : String(query.pinned),
        tag: query.tag,
        limit: query.limit,
        cursor: query.cursor,
      },
    }),
  getSession: (id: string, signal?: AbortSignal) =>
    request<SessionDetail>(`/sessions/${encodeURIComponent(id)}`, { signal }),
  updateSession: (id: string, body: UpdateSessionRequest) =>
    request<SessionSummary>(`/sessions/${encodeURIComponent(id)}`, { method: "PATCH", body }),
  deleteSession: (id: string) => request<void>(`/sessions/${encodeURIComponent(id)}`, { method: "DELETE" }),
  createAnalysis: (id: string, kind: AnalysisKind, language?: Language) =>
    request<Analysis>(`/sessions/${encodeURIComponent(id)}/analyses`, { method: "POST", body: { kind, language } }),
  /** `language` is the answer language, chosen independently of the interface. */
  sendMessage: (id: string, content: string, language?: Language) =>
    request<MessageExchange>(`/sessions/${encodeURIComponent(id)}/messages`, {
      method: "POST",
      body: { content, language },
    }),
  // agent (v1.1) — starting a run streams; see ./agent.ts
  listAgentRuns: (id: string, signal?: AbortSignal) =>
    request<AgentRun[]>(`/sessions/${encodeURIComponent(id)}/agent/runs`, { signal }),
  getAgentRun: (id: string, runId: string, signal?: AbortSignal) =>
    request<AgentRunDetail>(`/sessions/${encodeURIComponent(id)}/agent/runs/${encodeURIComponent(runId)}`, { signal }),
  exportSession: async (id: string, format: ExportFormat, analysisId?: string) => {
    const res = await request<Response>(`/sessions/${encodeURIComponent(id)}/export`, {
      raw: true,
      query: { format, analysis_id: analysisId },
    });
    const blob = await res.blob();
    const disposition = res.headers.get("Content-Disposition") ?? "";
    const match = /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(disposition);
    const filename = match ? decodeURIComponent(match[1]) : `session-${id.slice(0, 8)}.${format}`;
    return { blob, filename };
  },
};

/** One page of a document (1-based). `thumb` for page strips, `preview` for the stage. */
export function pageImageUrl(id: string, page: number, variant: PageImageVariant = "preview"): string {
  return buildUrl(`/sessions/${encodeURIComponent(id)}/pages/${page}/image`, { variant });
}

export function imageUrl(id: string, variant: ImageVariant = "preview"): string {
  return buildUrl(`/sessions/${encodeURIComponent(id)}/image`, variant === "preview" ? undefined : { variant });
}
