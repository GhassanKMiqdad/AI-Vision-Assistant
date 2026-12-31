import { describe, expect, it } from "vitest";
import { effectiveMime, typesLabel, validateUpload } from "./upload";

const limits = {
  max_upload_bytes: 15 * 1024 * 1024,
  accepted_mime_types: ["image/jpeg", "image/png", "image/webp", "application/pdf"],
};

describe("upload validation", () => {
  it("accepts supported types within the limit", () => {
    expect(validateUpload({ type: "image/jpeg", size: 2_000_000, name: "a.jpg" }, limits)).toBeNull();
    expect(validateUpload({ type: "application/pdf", size: 10, name: "a.pdf" }, limits)).toBeNull();
  });

  it("rejects unsupported types", () => {
    expect(validateUpload({ type: "image/gif", size: 100, name: "a.gif" }, limits)).toEqual({ kind: "type", mime: "image/gif" });
    expect(validateUpload({ type: "image/heic", size: 100, name: "a.heic" }, limits)?.kind).toBe("type");
  });

  it("rejects files above the server limit", () => {
    expect(validateUpload({ type: "image/png", size: limits.max_upload_bytes + 1 }, limits)).toEqual({
      kind: "size",
      size: limits.max_upload_bytes + 1,
      limit: limits.max_upload_bytes,
    });
  });

  it("rejects empty files", () => {
    expect(validateUpload({ type: "image/png", size: 0 }, limits)).toEqual({ kind: "empty" });
  });

  it("falls back to the extension when the browser gives no type", () => {
    expect(effectiveMime({ type: "", name: "Scan.JPEG" })).toBe("image/jpeg");
    expect(validateUpload({ type: "", size: 10, name: "photo.webp" }, limits)).toBeNull();
    expect(validateUpload({ type: "", size: 10, name: "notes.txt" }, limits)?.kind).toBe("type");
  });

  it("mirrors limits returned by /capabilities", () => {
    expect(validateUpload({ type: "application/pdf", size: 10 }, { ...limits, accepted_mime_types: ["image/png"] })?.kind).toBe("type");
    expect(typesLabel(limits.accepted_mime_types)).toBe("JPEG, PNG, WebP, PDF");
  });
});
