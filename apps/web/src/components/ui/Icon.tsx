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
  home: "M2.5 7.2L8 2.8l5.5 4.4v6.3H10V10H6v3.5H2.5z",
  history: "M8 5v3.2l2.2 1.4M2.8 8A5.2 5.2 0 108 2.8a5.2 5.2 0 00-4.6 2.8M3.2 2.8v2.8H6",
  settings: "M2.5 4.5h6.5M12 4.5h1.5M2.5 11.5h1.5M7 11.5h6.5M10.5 3v3M5.5 10v3",
  file: "M4 2.5h5l3 3v8H4zM9 2.5v3h3M6 9h4M6 11h3",
  image: "M2.5 3.5h11v9h-11zM2.5 10.5l3-3 3 3 2-2 3 3M10.5 6.2h.01",
  zoomIn: "M7 11.5a4.5 4.5 0 100-9 4.5 4.5 0 000 9zM10.3 10.3L13.5 13.5M5 7h4M7 5v4",
  zoomOut: "M7 11.5a4.5 4.5 0 100-9 4.5 4.5 0 000 9zM10.3 10.3L13.5 13.5M5 7h4",
  expand: "M3 6.5V3h3.5M9.5 3H13v3.5M13 9.5V13H9.5M6.5 13H3V9.5",
  chevron: "M6 3.5L10.5 8 6 12.5",
  chevronDown: "M3.5 6L8 10.5 12.5 6",
  mail: "M2.5 4h11v8.5h-11zM2.5 4.5L8 9l5.5-4.5",
  info: "M8 13.5a5.5 5.5 0 100-11 5.5 5.5 0 000 11zM8 7.2v3.8M8 5.2v.3",
  signOut: "M6.5 13.5h-3v-11h3M10 5l3 3-3 3M13 8H6",
  globe: "M8 13.5a5.5 5.5 0 100-11 5.5 5.5 0 000 11zM2.5 8h11M8 2.5c1.6 1.6 2.2 3.4 2.2 5.5S9.6 11.9 8 13.5M8 2.5C6.4 4.1 5.8 5.9 5.8 8s.6 3.9 2.2 5.5",
  eye: "M1.8 8S4 3.8 8 3.8 14.2 8 14.2 8 12 12.2 8 12.2 1.8 8 1.8 8zM8 10a2 2 0 100-4 2 2 0 000 4z",
} as const;

export type IconName = keyof typeof PATHS;
const DIRECTIONAL: ReadonlySet<IconName> = new Set<IconName>(["arrow", "chevron", "signOut"]);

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
