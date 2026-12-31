/**
 * Hand-written mirror of docs/architecture/API_SPECIFICATION.md (contract v1 + agent v1.1).
 * Keep field names and unions exactly as specified; the backend is the source of truth.
 *
 * Drift guard: `contract.check.ts` asserts at compile time that every type here is
 * mutually assignable with the generated OpenAPI types in `schema.gen.ts`
 * (`pnpm gen:api`), so `pnpm typecheck` fails the moment they disagree.
 */

export type Language = "ar" | "en";
export type Mode = "live" | "basic" | "demo";
export type CapabilityMode = Mode | "unavailable";

// ---------- Auth ----------
export interface RegisterRequest {
  email: string;
  password: string;
  display_name?: string | null;
  locale?: Language;
}
export interface LoginRequest {
  email: string;
  password: string;
}
export interface RefreshRequest {
  refresh_token: string;
}
export interface User {
  id: string;
  email: string;
  display_name: string | null;
  locale: Language;
  created_at: string;
  /** v1.2: null until the address is confirmed. */
  email_verified_at: string | null;
}
export interface AuthResponse {
  user: User;
  access_token: string;
  /** Web clients receive null: the refresh token lives only in the httpOnly cookie. */
  refresh_token: string | null;
  token_type: "bearer";
  expires_in: number;
}
export interface UpdateUserRequest {
  display_name?: string | null;
  locale?: Language | null;
}

// ---------- Account recovery (v1.2) ----------
export interface PasswordResetRequest {
  email: string;
}
export interface PasswordResetConfirm {
  token: string;
  password: string;
}
export interface EmailVerifyConfirm {
  token: string;
}
/** 202 body. `outbox` = development server: written to the server outbox, NOT delivered. */
export interface RecoveryAccepted {
  status: "accepted";
  delivery: "outbox" | "smtp";
}
export type EmailDelivery = "disabled" | "outbox" | "smtp";

// ---------- System ----------
export interface Health {
  status: "ok";
  version: string;
  database: "ok" | "unavailable";
}
export interface ProviderStatus {
  provider: string;
  model: string | null;
  mode: CapabilityMode;
  languages: Language[];
  note: string | null;
  /**
   * null = configured but not yet verified; true = the latest request/probe succeeded;
   * false = it failed. A `live` mode without `verified === true` is not a proven model.
   */
  verified: boolean | null;
  /** When `verified` was last established. */
  checked_at: string | null;
}
export interface CapabilityLimits {
  max_upload_bytes: number;
  accepted_mime_types: string[];
  max_pdf_pages: number;
  max_question_chars: number;
}
export interface Capabilities {
  vision: ProviderStatus;
  ocr: ProviderStatus;
  detection: ProviderStatus;
  /** Tool-using agent (v1.1); mode "unavailable" until a local model is configured. */
  agent: ProviderStatus;
  limits: CapabilityLimits;
  /** v1.2: how account e-mails (reset/verify) are delivered. */
  account: AccountCapabilities;
}
export interface AccountCapabilities {
  email_delivery: EmailDelivery;
}

// ---------- Sessions ----------
export interface Page<T> {
  items: T[];
  next_cursor: string | null;
}
export interface UpdateSessionRequest {
  title?: string | null;
  pinned?: boolean | null;
  tags?: string[] | null;
}
export interface SessionSummary {
  id: string;
  title: string;
  pinned: boolean;
  tags: string[];
  source_kind: "image" | "pdf";
  preview_url: string;
  snippet: string | null;
  analysis_count: number;
  message_count: number;
  created_at: string;
  updated_at: string;
}
export interface ImageAsset {
  mime_type: string;
  original_mime_type: string;
  width: number;
  height: number;
  size_bytes: number;
  page_count: number | null;
  sha256: string;
  exif_stripped: boolean;
}
export interface SessionDetail extends SessionSummary {
  image: ImageAsset;
  analyses: Analysis[];
  messages: Message[];
}

export type AnalysisKind = "describe" | "ocr" | "document";
export interface CreateAnalysisRequest {
  kind: AnalysisKind;
  language?: Language | null;
}
export interface ProviderRef {
  provider: string;
  model: string | null;
  mode: Mode;
}
export interface Analysis {
  id: string;
  session_id: string;
  kind: AnalysisKind;
  status: "completed" | "failed";
  language: Language;
  provider: ProviderRef;
  result: AnalysisResult | null;
  error: ErrorBody | null;
  created_at: string;
  completed_at: string | null;
  duration_ms: number | null;
}
/** Normalised 0..1, origin top-left of the preview image. */
export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
}
export interface DetectedObject {
  label: string;
  confidence: number | null;
  box: Box | null;
  source: "vlm" | "detector";
}
export interface TextBlock {
  text: string;
  confidence: number | null;
  box: Box | null;
  language: Language | "mixed" | null;
  line_index: number;
  /** v1.2: 1-based page; `box` is relative to that page's image. */
  page: number;
}
export type DocumentFieldKind = "date" | "amount" | "email" | "phone" | "url" | "number" | "text";
export interface DocumentField {
  key: string;
  value: string;
  kind: DocumentFieldKind;
  confidence: number | null;
}
export interface DocumentStructure {
  doc_type: string | null;
  fields: DocumentField[];
  pages: number;
}
export interface DominantColor {
  hex: string;
  ratio: number;
}
export interface ImageMeasurements {
  width: number;
  height: number;
  aspect_ratio: number;
  mean_brightness: number;
  contrast: number;
  sharpness: number | null;
  dominant_colors: DominantColor[];
  orientation: "landscape" | "portrait" | "square";
}
export interface QualityReport {
  ocr_mean_confidence: number | null;
  low_light: boolean;
  blurry: boolean;
  low_resolution: boolean;
  notes: string[];
}
export interface AnalysisResult {
  summary: string | null;
  objects: DetectedObject[];
  text_blocks: TextBlock[];
  full_text: string | null;
  document: DocumentStructure | null;
  tags: string[];
  measurements: ImageMeasurements;
  quality: QualityReport;
  warnings: string[];
  /** v1.2: pages whose image a model actually saw (empty in basic/OCR-only). */
  visual_pages: number[];
  /** v1.2: pages whose text was read. */
  text_pages: number[];
}

export interface CreateMessageRequest {
  content: string;
  language?: Language | null;
}
export interface Message {
  id: string;
  session_id: string;
  role: "user" | "assistant";
  content: string;
  provider: ProviderRef | null;
  status: "completed" | "failed";
  error: ErrorBody | null;
  created_at: string;
  /** v1.2: analysis whose summary/text grounded this answer; null = unknown (never inferred). */
  grounding_analysis_id: string | null;
}
export interface MessageExchange {
  user_message: Message;
  assistant_message: Message;
}

export interface ListSessionsQuery {
  q?: string;
  pinned?: boolean;
  tag?: string;
  limit?: number;
  cursor?: string;
}

export type ExportFormat = "txt" | "md" | "json";
/** GET /sessions/{id}/image?variant= — `thumb` (≤320 px) is for lists, `preview` for the stage. */
export type ImageVariant = "preview" | "original" | "thumb";
/** GET /sessions/{id}/pages/{n}/image?variant= */
export type PageImageVariant = "preview" | "thumb";

// ---------- Agent (v1.1) ----------
export type AgentRunStatus = "running" | "completed" | "step_limit" | "failed";
export interface CreateAgentRunRequest {
  task: string;
  language?: Language | null;
  /** Grant the `write` permission (set_tags, rename_session) for this run. Default false. */
  allow_write?: boolean;
}
export interface AgentRun {
  id: string;
  session_id: string;
  task: string;
  language: Language;
  status: AgentRunStatus;
  provider: string;
  model: string | null;
  /** "live" | "demo" per the spec; typed as the contract declares it. */
  mode: string;
  /** "read" | "analyze" | "write" */
  permissions: string[];
  answer: string | null;
  /** `{code, message}` when the run failed. */
  error: Record<string, unknown> | null;
  step_count: number;
  tool_call_count: number;
  user_message_id: string | null;
  assistant_message_id: string | null;
  duration_ms: number | null;
  created_at: string;
  completed_at: string | null;
}
export interface AgentStep {
  seq: number;
  step: number;
  /** model_reply | tool_call | tool_result | tool_error | final | error */
  type: string;
  tool: string | null;
  data: Record<string, unknown>;
  duration_ms: number | null;
  created_at: string;
}
export interface AgentRunDetail extends AgentRun {
  steps: AgentStep[];
}

/*
 * Server-Sent Events of POST /sessions/{id}/agent/runs (API_SPECIFICATION §6).
 * OpenAPI cannot describe event-stream frames, so these are hand-written; their
 * `run` and `*_message` members reuse the contract-checked AgentRun and Message.
 */
export interface AgentRunStartedData {
  run: AgentRun;
  user_message: Message;
}
export interface AgentModelReplyData {
  step: number;
  /** Names of the tools the model asked for in this step. */
  tool_calls: string[];
  content: string;
}
export interface AgentToolCallData {
  step: number;
  id: string;
  name: string;
  arguments: Record<string, unknown>;
}
export interface AgentToolResultData {
  step: number;
  id: string;
  name: string;
  /** First 400 characters of the observation (JSON text). */
  preview: string;
  duplicate: boolean;
  duration_ms: number | null;
}
export interface AgentToolErrorData {
  step: number;
  id: string;
  name: string;
  code: string;
  message: string;
  duration_ms: number | null;
}
export interface AgentFinalData {
  run: AgentRun;
  assistant_message: Message | null;
}
export interface AgentErrorData {
  run: AgentRun;
  assistant_message: Message | null;
  code: string;
  message: string;
}
export type AgentEvent =
  | { event: "run_started"; data: AgentRunStartedData }
  | { event: "model_reply"; data: AgentModelReplyData }
  | { event: "tool_call"; data: AgentToolCallData }
  | { event: "tool_result"; data: AgentToolResultData }
  | { event: "tool_error"; data: AgentToolErrorData }
  | { event: "final"; data: AgentFinalData }
  | { event: "error"; data: AgentErrorData };
export type AgentEventName = AgentEvent["event"];

// ---------- Errors ----------
export type ErrorCode =
  | "bad_request"
  | "unauthorized"
  | "forbidden"
  | "not_found"
  | "conflict"
  | "file_too_large"
  | "unsupported_media_type"
  | "validation_error"
  | "invalid_image"
  | "rate_limited"
  | "provider_error"
  | "provider_unavailable"
  | "provider_timeout"
  | "internal_error"
  | "incomplete_media";

export interface ErrorBody {
  code: ErrorCode;
  message: string;
  /** An object, or a list of `{loc, msg}` for `validation_error`. */
  details: Record<string, unknown> | Record<string, unknown>[] | null;
  request_id: string | null;
}
export interface ErrorResponse {
  error: ErrorBody;
}
