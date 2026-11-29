import type { SVGProps } from "react";

/** Hairline icon set, drawn for this product. Directional glyphs carry `flip-rtl`. */
const PATHS = {
  arrow: "M3 8h10M9 4l4 4-4 4",
  close: "M4 4l8 8M12 4l-8 8",
  plus: "M8 3v10M3 8h10",
  pin: "M6 2.5h4M7 2.5v4L4.5 9h7L9 6.5v-4M8 9v4.5",
  trash: "M3 4.5h10M6.5 4.5V3h3v1.5M4.5 4.5l.6 8.5h5.8l.6-8.5",
  copy: "M5.5 5.5h7v7h-7zM3.5 10.5v-7h7",
  download: "M8 2.5v8M4.5 7l3.5 3.5L11.5 7M3 13.5h10",
  speaker: "M3 6.5h2.5L9 3.5v9L5.5 9.5H3zM11 6a3 3 0 010 4M12.5 4.5a5 5 0 010 7",
  pause: "M5.5 4v8M10.5 4v8",
  play: "M5 3.5l7.5 4.5L5 12.5z",
  stop: "M4.5 4.5h7v7h-7z",
  camera: "M2.5 5h2.5l1.2-1.5h3.6L11 5h2.5v7.5h-11zM8 11a2.3 2.3 0 100-4.6A2.3 2.3 0 008 11z",
  search: "M7 11.5a4.5 4.5 0 100-9 4.5 4.5 0 000 9zM10.3 10.3L13.5 13.5",
  retry: "M12.5 8a4.5 4.5 0 11-1.3-3.2M12.5 3v2.5H10",
  layers: "M8 2.5l5.5 3L8 8.5l-5.5-3zM2.5 8L8 11l5.5-3M2.5 10.5L8 13.5l5.5-3",
  edit: "M3 13l.6-2.8L10.5 3.3l2.2 2.2-6.9 6.9zM9.3 4.5l2.2 2.2",
  theme: "M8 2.5a5.5 5.5 0 100 11zM8 2.5a5.5 5.5 0 010 11",
  upload: "M8 10.5v-8M4.5 6L8 2.5 11.5 6M3 13.5h10",
  warn: "M8 2.5l6 10.5H2zM8 6.5v3M8 11.2v.3",
  check: "M3 8.5l3 3 7-7",
  tag: "M2.5 2.5h5.5l5.5 5.5-5.5 5.5L2.5 8zM5.5 5.5h.01",
} as const;

export type IconName = keyof typeof PATHS;
const DIRECTIONAL: ReadonlySet<IconName> = new Set<IconName>(["arrow"]);

export function Icon({
  name,
  size = 16,
  className,
  ...rest
}: { name: IconName; size?: number } & Omit<SVGProps<SVGSVGElement>, "name">) {
  return (
    <svg
      viewBox="0 0 16 16"
      width={size}
      height={size}
      fill="none"
      stroke="currentColor"
      strokeWidth={1.25}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
      className={[DIRECTIONAL.has(name) ? "flip-rtl" : "", className].filter(Boolean).join(" ") || undefined}
      {...rest}
    >
      <path d={PATHS[name]} />
    </svg>
  );
}
