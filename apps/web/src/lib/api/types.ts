/**
 * Hand-written mirror of docs/architecture/API_SPECIFICATION.md (contract v1).
 * Keep field names and unions exactly as specified; the backend is the source of truth.
 */

export type Language = "ar" | "en";
export type Mode = "live" | "basic" | "demo";
export type CapabilityMode = Mode | "unavailable";

// ---------- Auth ----------
export interface RegisterRequest {
  email: string;
  password: string;
  display_name?: string;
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
  locale?: Language;
}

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
  limits: CapabilityLimits;
}

// ---------- Sessions ----------
export interface Page<T> {
  items: T[];
  next_cursor: string | null;
}
export interface UpdateSessionRequest {
  title?: string;
  pinned?: boolean;
  tags?: string[];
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
  language?: Language;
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
}

export interface CreateMessageRequest {
  content: string;
  language?: Language;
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
  | "internal_error";

export interface ErrorBody {
  code: ErrorCode;
  message: string;
  details?: Record<string, unknown> | null;
  request_id: string | null;
}
export interface ErrorResponse {
  error: ErrorBody;
}
