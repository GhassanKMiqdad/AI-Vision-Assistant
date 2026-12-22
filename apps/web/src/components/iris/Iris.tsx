"use client";

import { useId, useLayoutEffect, useMemo, useRef, useState } from "react";
import { bladeShapes, openingRadius, toPath, type BladeShape, type IrisState } from "@/lib/iris";
import { useReducedMotion } from "@/lib/prefs";
import { restingPose, useIrisMotion, type IrisMotion, type IrisPose } from "./useIrisMotion";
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
  className?: string;
}

function lit(s: BladeShape): string {
  const mid = Math.atan2(
    s.outline.reduce((a, p) => a + p.y, 0),
    s.outline.reduce((a, p) => a + p.x, 0),
  );
  return `${Math.round(6 + (0.5 + 0.5 * Math.cos(mid - LIGHT)) * 20)}%`;
}

function place(line: Element, x1: number, y1: number, x2: number, y2: number) {
  line.setAttribute("x1", String(x1));
  line.setAttribute("y1", String(y1));
  line.setAttribute("x2", String(x2));
  line.setAttribute("y2", String(y2));
}

/** Writes a pose straight to the SVG that `IrisGlyph` rendered. */
function paint(svg: SVGSVGElement, pose: IrisPose) {
  const rOpen = openingRadius(pose.aperture, R);
  const reticle = svg.querySelector("[data-part=reticle]");
  if (reticle) {
    const arm = rOpen * 0.32;
    reticle.setAttribute("opacity", String(Math.min(1, pose.aperture * 1.4)));
    place(reticle.children[0], -arm, 0, arm, 0);
    place(reticle.children[1], 0, -arm, 0, arm);
  }
  svg.querySelector("[data-part=scan]")?.setAttribute("r", String(rOpen * 0.78));
  const blades = svg.querySelectorAll("[data-part=blade]");
  bladeShapes(pose.aperture, pose.rotation, R).forEach((s, i) => {
    const [path, edge] = blades[i].children;
    path.setAttribute("d", toPath(s.outline));
    (path as SVGPathElement).style.setProperty("--lit", lit(s));
    place(edge, s.edge[0].x, s.edge[0].y, s.edge[1].x, s.edge[1].y);
  });
}

/** The SVG iris: first paint everywhere, the header mark, and the fallback for WebGL. */
export function Iris(props: IrisProps) {
  const reduced = useReducedMotion();
  const motion = useIrisMotion(props.state, reduced);
  return <IrisGlyph {...props} motion={motion} reduced={reduced} />;
}

export function IrisGlyph({
  state,
  size = 48,
  label,
  detailed = false,
  motion,
  reduced,
  className,
}: IrisProps & { motion: IrisMotion; reduced: boolean }) {
  const uid = useId().replace(/:/g, "");
  const svg = useRef<SVGSVGElement>(null);
  // The markup always describes the first pose, so React never rewrites what `paint` drew.
  const [pose] = useState(() => restingPose(state));
  const shapes = useMemo(() => bladeShapes(pose.aperture, pose.rotation, R), [pose]);
  // `state` adds or removes the scan ring, which then needs the current pose.
  useLayoutEffect(() => motion.subscribe((p) => svg.current && paint(svg.current, p)), [motion, state]);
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
      ref={svg}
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
          <g className={styles.reticle} data-part="reticle" opacity={Math.min(1, pose.aperture * 1.4)}>
            <line x1={-rOpen * 0.32} y1="0" x2={rOpen * 0.32} y2="0" />
            <line x1="0" y1={-rOpen * 0.32} x2="0" y2={rOpen * 0.32} />
          </g>
          {state === "analysing" && (
            <circle r={rOpen * 0.78} className={styles.scan} data-part="scan" pathLength={100} />
          )}
          {shapes.map((s, i) => {
            const isCap = i === shapes.length - 1;
            return (
              <g key={i} data-part="blade">
                <path
                  d={toPath(s.outline)}
                  className={styles.blade}
                  style={{ ["--lit" as string]: lit(s) }}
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
