/**
 * Seven-blade aperture geometry, shared by the SVG iris and the WebGL hero.
 *
 * The opening is a regular heptagon of inradius r. Blade k is bounded by the
 * heptagon side V_k→V_{k+1}, extended to the barrel, and the barrel arc back to
 * the angle of V_k. Blades are painted so each sits above the next; because the
 * overlap is cyclic, the last blade's overlap onto the first is painted again
 * as a "cap". The rotation direction is optical and never mirrors in RTL.
 */

export type IrisState = "idle" | "armed" | "ingest" | "analysing" | "resolved" | "error";

export const BLADES = 7;

/** From tokens.json → iris.apertures */
export const APERTURE: Record<IrisState, number> = {
  idle: 0.18,
  armed: 0.55,
  ingest: 1.0,
  analysing: 0.72,
  resolved: 1.0,
  error: 0.35,
};

export interface Pt {
  x: number;
  y: number;
}

const TAU = Math.PI * 2;

export function openingRadius(aperture: number, R: number): number {
  const a = Math.min(1, Math.max(0, aperture));
  return R * (0.07 + 0.78 * a);
}

/** Heptagon vertices of the opening. */
export function vertices(aperture: number, rotation: number, R: number): Pt[] {
  const r = openingRadius(aperture, R);
  const rv = r / Math.cos(Math.PI / BLADES);
  // Real irises twist slightly as they close.
  const twist = (1 - aperture) * 0.55;
  const pts: Pt[] = [];
  for (let k = 0; k < BLADES; k++) {
    const phi = rotation + twist + (k * TAU) / BLADES - Math.PI / 2;
    pts.push({ x: rv * Math.cos(phi), y: rv * Math.sin(phi) });
  }
  return pts;
}

/** Point where the ray from a through b meets the circle of radius R (beyond b). */
function extendToCircle(a: Pt, b: Pt, R: number): Pt {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const A = dx * dx + dy * dy;
  const B = 2 * (a.x * dx + a.y * dy);
  const C = a.x * a.x + a.y * a.y - R * R;
  const disc = Math.max(0, B * B - 4 * A * C);
  const t = (-B + Math.sqrt(disc)) / (2 * A);
  return { x: a.x + dx * t, y: a.y + dy * t };
}

function angleOf(p: Pt): number {
  return Math.atan2(p.y, p.x);
}

/** Sample the barrel arc from angle `from` decreasing to `to` (counter-sweep). */
function arc(from: number, to: number, R: number, steps = 10): Pt[] {
  let end = to;
  while (end > from) end -= TAU;
  const out: Pt[] = [];
  for (let i = 0; i <= steps; i++) {
    const t = from + ((end - from) * i) / steps;
    out.push({ x: R * Math.cos(t), y: R * Math.sin(t) });
  }
  return out;
}

export interface BladeShape {
  /** Closed outline of the blade (or cap). */
  outline: Pt[];
  /** The visible leading edge, from the opening vertex out to the barrel. */
  edge: [Pt, Pt];
}

/**
 * Blade outlines in paint order (bottom → top), followed by the cap.
 * `R` is the barrel radius; outlines extend slightly past it and should be clipped.
 */
export function bladeShapes(aperture: number, rotation: number, R: number): BladeShape[] {
  const V = vertices(aperture, rotation, R);
  const Rx = R * 1.04;
  const shapes: BladeShape[] = [];
  const blade = (k: number): BladeShape => {
    const a = V[k];
    const b = V[(k + 1) % BLADES];
    const e = extendToCircle(a, b, Rx);
    const outline = [a, e, ...arc(angleOf(e), angleOf(a), Rx)];
    return { outline, edge: [a, e] };
  };
  // Paint k = 6..0 so blade k-1 lies above blade k.
  for (let k = BLADES - 1; k >= 0; k--) shapes.push(blade(k));
  // Cap: blade 6 must lie above blade 0 where they overlap.
  const last = BLADES - 1;
  const v0 = V[0];
  const e6 = extendToCircle(V[last], v0, Rx);
  shapes.push({ outline: [v0, e6, ...arc(angleOf(e6), angleOf(v0), Rx)], edge: [v0, e6] });
  return shapes;
}

export function toPath(points: Pt[]): string {
  return (
    points.map((p, i) => `${i === 0 ? "M" : "L"}${p.x.toFixed(2)} ${p.y.toFixed(2)}`).join(" ") + " Z"
  );
}

const STOPS = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16];
/** Display f-number for an aperture value (idle ≈ f/16, armed ≈ f/5.6). */
export function fNumber(aperture: number): string {
  const raw = 1.4 * Math.pow(2, ((1 - aperture) / 0.82) * 3.5);
  let best = STOPS[0];
  for (const s of STOPS) if (Math.abs(s - raw) < Math.abs(best - raw)) best = s;
  return `f/${best}`;
}

/** Cubic-bezier evaluator for token easings. */
export function bezier(x1: number, y1: number, x2: number, y2: number) {
  const cx = 3 * x1;
  const bx = 3 * (x2 - x1) - cx;
  const ax = 1 - cx - bx;
  const cy = 3 * y1;
  const by = 3 * (y2 - y1) - cy;
  const ay = 1 - cy - by;
  const sx = (t: number) => ((ax * t + bx) * t + cx) * t;
  const sy = (t: number) => ((ay * t + by) * t + cy) * t;
  const dx = (t: number) => (3 * ax * t + 2 * bx) * t + cx;
  return (x: number) => {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    let t = x;
    for (let i = 0; i < 6; i++) {
      const d = dx(t);
      if (Math.abs(d) < 1e-6) break;
      t -= (sx(t) - x) / d;
    }
    return sy(Math.min(1, Math.max(0, t)));
  };
}

export const EASE = {
  shutter: bezier(0.7, 0, 0.2, 1),
  settle: bezier(0.16, 1, 0.3, 1),
  standard: bezier(0.4, 0, 0.2, 1),
};
