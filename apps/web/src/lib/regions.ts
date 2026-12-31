import type { Analysis, Box } from "./api/types";

export interface Region {
  /** `o3` for the 4th detected object, `t0` for the first text block. */
  id: string;
  layer: "perception" | "text";
  /** 1-based annotation number shown on the plate and on the image. */
  n: number;
  label: string;
  box: Box;
  /** 1-based page the box is relative to. */
  page: number;
}

/**
 * The page detected objects belong to. Objects carry no page of their own, so their
 * boxes are drawn only when exactly one page image was seen by the model (or, for
 * results stored before v1.2 with no page lists, on page 1). Otherwise: not drawn.
 */
export function objectsPage(analysis: Analysis | null | undefined): number | null {
  const r = analysis?.result;
  if (!r) return null;
  const seen = r.visual_pages ?? [];
  if (seen.length === 1) return seen[0];
  if (seen.length === 0) return 1;
  return null;
}

/** "1–3", "1, 3, 5": compact, Western digits (technical metadata). */
export function pageRanges(pages: number[]): string {
  const sorted = Array.from(new Set(pages)).sort((a, b) => a - b);
  const out: string[] = [];
  for (let i = 0; i < sorted.length; i++) {
    const start = sorted[i];
    let end = start;
    while (i + 1 < sorted.length && sorted[i + 1] === end + 1) end = sorted[++i];
    out.push(end > start ? `${start}–${end}` : String(start));
  }
  return out.join(", ");
}

function validBox(b: Box | null | undefined): b is Box {
  return (
    !!b &&
    [b.x, b.y, b.w, b.h].every((v) => Number.isFinite(v)) &&
    b.w > 0 &&
    b.h > 0 &&
    b.x >= -0.001 &&
    b.y >= -0.001 &&
    b.x + b.w <= 1.001 &&
    b.y + b.h <= 1.001
  );
}

/**
 * Regions to draw, strictly from boxes the model returned. Findings without a
 * box keep their number on the plate but are never drawn (no invented boxes).
 */
export function regionsFor(analysis: Analysis | null | undefined, page?: number): Region[] {
  const r = analysis?.result;
  if (!r) return [];
  const out: Region[] = [];
  const op = objectsPage(analysis);
  if (op !== null && (page === undefined || page === op)) {
    r.objects.forEach((o, i) => {
      if (validBox(o.box)) out.push({ id: `o${i}`, layer: "perception", n: i + 1, label: o.label, box: o.box, page: op });
    });
  }
  r.text_blocks.forEach((tb, i) => {
    const p = tb.page ?? 1;
    if (page !== undefined && p !== page) return;
    if (validBox(tb.box)) out.push({ id: `t${i}`, layer: "text", n: i + 1, label: tb.text, box: tb.box, page: p });
  });
  return out;
}

/** Extracted text only, in reading order, with page markers when there are several pages. */
export function extractedText(analysis: Analysis, pageLabel?: (n: number) => string): string {
  const r = analysis.result;
  if (!r) return "";
  if (r.text_blocks.length) {
    const pages = Array.from(new Set(r.text_blocks.map((b) => b.page ?? 1)));
    if (pages.length > 1 && pageLabel) {
      return pages
        .map((p) => `${pageLabel(p)}\n${r.text_blocks.filter((b) => (b.page ?? 1) === p).map((b) => b.text).join("\n")}`)
        .join("\n\n");
    }
    return r.text_blocks.map((b) => b.text).join("\n");
  }
  return r.full_text ?? "";
}

/** Plain text for copy / speech, in reading order. */
export function plateText(analysis: Analysis): string {
  const r = analysis.result;
  if (!r) return "";
  const parts: string[] = [];
  if (r.summary) parts.push(r.summary);
  if (r.objects.length) parts.push(r.objects.map((o, i) => `${i + 1}. ${o.label}`).join("\n"));
  if (r.full_text) parts.push(r.full_text);
  else if (r.text_blocks.length) parts.push(r.text_blocks.map((b) => b.text).join("\n"));
  if (r.document?.fields.length) parts.push(r.document.fields.map((f) => `${f.key}: ${f.value}`).join("\n"));
  return parts.join("\n\n");
}
