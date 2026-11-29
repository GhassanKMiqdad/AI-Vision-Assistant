import { bladeShapes } from "@/lib/iris";

const EDGES = bladeShapes(0.42, 0, 100).map((s) => s.edge);

/** Static iris glyph in Iris violet: the mark of the machine's voice. */
export function IrisMarkGlyph({ className, size = 14 }: { className?: string; size?: number }) {
  return (
    <svg
      viewBox="-104 -104 208 208"
      width={size}
      height={size}
      aria-hidden="true"
      focusable="false"
      className={className}
      style={{ color: "var(--c-iris)", direction: "ltr", flex: "none" }}
    >
      <circle r="100" fill="none" stroke="currentColor" strokeWidth="12" />
      {EDGES.slice(0, 7).map(([a, b], i) => (
        <line key={i} x1={a.x} y1={a.y} x2={b.x * 0.96} y2={b.y * 0.96} stroke="currentColor" strokeWidth="11" strokeLinecap="round" />
      ))}
    </svg>
  );
}
