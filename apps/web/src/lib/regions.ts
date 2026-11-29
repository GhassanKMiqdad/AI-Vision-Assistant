import type { Analysis, Box } from "./api/types";

export interface Region {
  /** `o3` for the 4th detected object, `t0` for the first text block. */
  id: string;
  layer: "perception" | "text";
  /** 1-based annotation number shown on the plate and on the image. */
  n: number;
  label: string;
  box: Box;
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
export function regionsFor(analysis: Analysis | null | undefined): Region[] {
  const r = analysis?.result;
  if (!r) return [];
  const out: Region[] = [];
  r.objects.forEach((o, i) => {
    if (validBox(o.box)) out.push({ id: `o${i}`, layer: "perception", n: i + 1, label: o.label, box: o.box });
  });
  r.text_blocks.forEach((tb, i) => {
    if (validBox(tb.box)) out.push({ id: `t${i}`, layer: "text", n: i + 1, label: tb.text, box: tb.box });
  });
  return out;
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
