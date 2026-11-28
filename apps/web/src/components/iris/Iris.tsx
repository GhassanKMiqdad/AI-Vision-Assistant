"use client";

import { useId, useMemo } from "react";
import { bladeShapes, openingRadius, toPath, type IrisState } from "@/lib/iris";
import { useReducedMotion } from "@/lib/prefs";
import { useIrisMotion, type IrisPose } from "./useIrisMotion";
import styles from "./Iris.module.css";

const R = 100;
const LIGHT = (-3 * Math.PI) / 4; // key light from the top-left; optical, never mirrored

export interface IrisProps {
  state: IrisState;
  /** Rendered size in px (or any CSS length). */
  size?: number | string;
  /** Accessible status text. When omitted the iris is decorative. */
  label?: string;
  /** Show the lens-barrel ticks (hero sizes only). */
  detailed?: boolean;
  /** Drive the pose from outside (e.g. shared with the WebGL hero). */
  pose?: IrisPose;
  className?: string;
}

/** The SVG iris: first paint everywhere, the header mark, and the fallback for WebGL. */
export function Iris(props: IrisProps) {
  const reduced = useReducedMotion();
  const own = useIrisMotion(props.state, reduced || !!props.pose);
  const pose = props.pose ?? own;
  return <IrisGlyph {...props} pose={pose} reduced={reduced} />;
}

export function IrisGlyph({
  state,
  size = 48,
  label,
  detailed = false,
  pose,
  reduced,
  className,
}: IrisProps & { pose: IrisPose; reduced: boolean }) {
  const uid = useId().replace(/:/g, "");
  const shapes = useMemo(() => bladeShapes(pose.aperture, pose.rotation, R), [pose.aperture, pose.rotation]);
  const rOpen = openingRadius(pose.aperture, R);
  const ticks = useMemo(() => {
    if (!detailed) return null;
    const out: { x1: number; y1: number; x2: number; y2: number; major: boolean }[] = [];
    const n = 84;
    for (let i = 0; i < n; i++) {
      const a = (i / n) * Math.PI * 2 - Math.PI / 2;
      const major = i % 12 === 0;
      const r1 = 104;
      const r2 = major ? 111 : 107;
      out.push({ x1: r1 * Math.cos(a), y1: r1 * Math.sin(a), x2: r2 * Math.cos(a), y2: r2 * Math.sin(a), major });
    }
    return out;
  }, [detailed]);

  return (
    <svg
      className={[styles.iris, className].filter(Boolean).join(" ")}
      data-state={state}
      data-reduced={reduced ? "true" : undefined}
      viewBox={detailed ? "-116 -116 232 232" : "-104 -104 208 208"}
      width={size}
      height={size}
      role={label ? "img" : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
      focusable="false"
    >
      <defs>
        <clipPath id={`clip-${uid}`}>
          <circle r={R} />
        </clipPath>
        <linearGradient id={`rim-${uid}`} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" className={styles.rimLight} />
          <stop offset="0.55" className={styles.rimMid} />
          <stop offset="1" className={styles.rimDark} />
        </linearGradient>
      </defs>

      {ticks && (
        <g className={styles.ticks}>
          <circle r={113} className={styles.barrel} />
          {ticks.map((t, i) => (
            <line key={i} x1={t.x1} y1={t.y1} x2={t.x2} y2={t.y2} data-major={t.major || undefined} />
          ))}
        </g>
      )}

      <g className={styles.body}>
        <circle r={R} className={styles.well} />
        <g clipPath={`url(#clip-${uid})`}>
          {/* What the aperture reveals: a lumen reticle and, while analysing, the scan ring. */}
          <g className={styles.reticle} opacity={Math.min(1, pose.aperture * 1.4)}>
            <line x1={-rOpen * 0.32} y1="0" x2={rOpen * 0.32} y2="0" />
            <line x1="0" y1={-rOpen * 0.32} x2="0" y2={rOpen * 0.32} />
          </g>
          {state === "analysing" && (
            <circle r={rOpen * 0.78} className={styles.scan} pathLength={100} />
          )}
          {shapes.map((s, i) => {
            const isCap = i === shapes.length - 1;
            const mid = Math.atan2(
              s.outline.reduce((a, p) => a + p.y, 0),
              s.outline.reduce((a, p) => a + p.x, 0),
            );
            const lit = 0.5 + 0.5 * Math.cos(mid - LIGHT);
            return (
              <g key={i}>
                <path
                  d={toPath(s.outline)}
                  className={styles.blade}
                  style={{ ["--lit" as string]: `${Math.round(6 + lit * 20)}%` }}
                  data-cap={isCap || undefined}
                />
                <line
                  x1={s.edge[0].x}
                  y1={s.edge[0].y}
                  x2={s.edge[1].x}
                  y2={s.edge[1].y}
                  className={styles.edge}
                />
              </g>
            );
          })}
        </g>
        <circle r={R} className={styles.rim} stroke={`url(#rim-${uid})`} />
      </g>
    </svg>
  );
}
