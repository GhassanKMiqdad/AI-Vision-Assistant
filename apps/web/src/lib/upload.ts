import type { CapabilityLimits } from "./api/types";

export type UploadIssue =
  | { kind: "empty" }
  | { kind: "type"; mime: string }
  | { kind: "size"; size: number; limit: number };

const EXT_TO_MIME: Record<string, string> = {
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  png: "image/png",
  webp: "image/webp",
  pdf: "application/pdf",
};

const MIME_LABEL: Record<string, string> = {
  "image/jpeg": "JPEG",
  "image/png": "PNG",
  "image/webp": "WebP",
  "application/pdf": "PDF",
};

/** Browsers sometimes leave `type` empty (e.g. drag from some apps); fall back to the extension. */
export function effectiveMime(file: { type: string; name?: string }): string {
  if (file.type) return file.type.toLowerCase();
  const ext = file.name?.split(".").pop()?.toLowerCase() ?? "";
  return EXT_TO_MIME[ext] ?? "";
}

/** Mirror of the server's checks, so obvious mistakes never leave the device. */
export function validateUpload(
  file: { type: string; size: number; name?: string },
  limits: Pick<CapabilityLimits, "max_upload_bytes" | "accepted_mime_types">,
): UploadIssue | null {
  if (file.size === 0) return { kind: "empty" };
  const mime = effectiveMime(file);
  if (!limits.accepted_mime_types.map((m) => m.toLowerCase()).includes(mime)) return { kind: "type", mime };
  if (file.size > limits.max_upload_bytes) return { kind: "size", size: file.size, limit: limits.max_upload_bytes };
  return null;
}

export function typesLabel(mimes: string[]): string {
  return mimes.map((m) => MIME_LABEL[m] ?? m.split("/").pop()?.toUpperCase() ?? m).join(", ");
}

export function acceptAttribute(mimes: string[]): string {
  return mimes.join(",");
}
