"use client";

import dynamic from "next/dynamic";
import { useEffect, useState } from "react";
import type { IrisState } from "@/lib/iris";
import { useReducedMotion } from "@/lib/prefs";
import { IrisGlyph } from "./Iris";
import { useIrisMotion } from "./useIrisMotion";
import styles from "./IrisHero.module.css";

const IrisGL = dynamic(() => import("./IrisGL"), { ssr: false, loading: () => null });

function webglAvailable(): boolean {
  try {
    const c = document.createElement("canvas");
    return !!(c.getContext("webgl2") || c.getContext("webgl"));
  } catch {
    return false;
  }
}

/**
 * The hero iris. The SVG paints first (and stays, if WebGL is missing or motion
 * is reduced); the three.js aperture is fetched when the browser is idle and
 * crossfades in once its first frame is ready.
 */
export function IrisHero({ state, label, className }: { state: IrisState; label?: string; className?: string }) {
  const reduced = useReducedMotion();
  const motion = useIrisMotion(state, reduced);
  const [wantGL, setWantGL] = useState(false);
  const [glReady, setGlReady] = useState(false);

  useEffect(() => {
    if (reduced) return;
    const w = window as Window & { requestIdleCallback?: (cb: () => void, o?: { timeout: number }) => number; cancelIdleCallback?: (id: number) => void };
    const go = () => {
      if (webglAvailable()) setWantGL(true);
    };
    if (w.requestIdleCallback) {
      const id = w.requestIdleCallback(go, { timeout: 1500 });
      return () => w.cancelIdleCallback?.(id);
    }
    const id = window.setTimeout(go, 400);
    return () => window.clearTimeout(id);
  }, [reduced]);

  const useGL = wantGL && !reduced;

  return (
    <div
      className={[styles.hero, className].filter(Boolean).join(" ")}
      data-gl={useGL && glReady ? "ready" : undefined}
      role={label ? "img" : undefined}
      aria-label={label}
    >
      <div className={styles.svg}>
        <IrisGlyph state={state} motion={motion} reduced={reduced} size="100%" detailed />
      </div>
      {useGL && (
        <div className={styles.gl}>
          <IrisGL motion={motion} state={state} onReady={() => setGlReady(true)} />
        </div>
      )}
    </div>
  );
}
