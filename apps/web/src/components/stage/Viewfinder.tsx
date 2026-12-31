import type { CSSProperties, ReactNode } from "react";
import styles from "./Viewfinder.module.css";

/**
 * Viewfinder framing: corner brackets and crop marks around whatever the
 * machine is looking at. Never a rounded card.
 */
export function Viewfinder({
  children,
  active,
  tone = "neutral",
  className,
  style,
}: {
  children: ReactNode;
  active?: boolean;
  tone?: "neutral" | "danger";
  className?: string;
  style?: CSSProperties;
}) {
  return (
    <div
      className={[styles.frame, className].filter(Boolean).join(" ")}
      data-active={active || undefined}
      data-tone={tone}
      style={style}
    >
      <span className={styles.corner} data-c="ss" aria-hidden="true" />
      <span className={styles.corner} data-c="se" aria-hidden="true" />
      <span className={styles.corner} data-c="es" aria-hidden="true" />
      <span className={styles.corner} data-c="ee" aria-hidden="true" />
      <span className={styles.crop} data-e="top" aria-hidden="true" />
      <span className={styles.crop} data-e="bottom" aria-hidden="true" />
      <span className={styles.crop} data-e="start" aria-hidden="true" />
      <span className={styles.crop} data-e="end" aria-hidden="true" />
      {children}
    </div>
  );
}

/** Monospace meta strip: `4032×3024 · 2.1 MB · JPEG`. Western digits in every locale. */
export function MetaStrip({ items, className }: { items: (ReactNode | null | false)[]; className?: string }) {
  const shown = items.filter(Boolean);
  return (
    <p className={[styles.meta, "t-mono t-micro", className].filter(Boolean).join(" ")}>
      {shown.map((it, i) => (
        <span key={i} className={styles.metaGroup}>
          <span className={styles.metaItem} dir="ltr">
            {it}
          </span>
          {i < shown.length - 1 && (
            <span className={styles.sep} aria-hidden="true">
              ·
            </span>
          )}
        </span>
      ))}
    </p>
  );
}
