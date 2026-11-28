"use client";

import { useEffect, useRef, useState } from "react";
import { APERTURE, BLADES, EASE, type IrisState } from "@/lib/iris";

export interface IrisPose {
  aperture: number;
  /** Radians. Positive is clockwise on screen in every locale. */
  rotation: number;
}

const DETENT = (Math.PI * 2) / BLADES;
const DETENT_INTERVAL = 760;
const DETENT_DURATION = 240;
const BREATH_PERIOD = 6000;
const BREATH_AMPLITUDE = 0.028;

/**
 * Drives the aperture with the token easings: shutter for ingest, settle for
 * everything else, a 6 s breath when idle and 1/7-turn detents while a real
 * request is in flight. Reduced motion returns the static pose for the state.
 */
export function useIrisMotion(state: IrisState, reduced: boolean): IrisPose {
  const [pose, setPose] = useState<IrisPose>({ aperture: APERTURE[state], rotation: 0 });
  const poseRef = useRef(pose);
  const rotationBase = useRef(0);

  useEffect(() => {
    if (reduced) {
      const id = requestAnimationFrame(() => {
        const next = { aperture: APERTURE[state], rotation: rotationBase.current };
        poseRef.current = next;
        setPose(next);
      });
      return () => cancelAnimationFrame(id);
    }

    const from = poseRef.current.aperture;
    const to = APERTURE[state];
    const duration = state === "ingest" ? 160 : 420;
    const ease = state === "ingest" ? EASE.shutter : EASE.settle;
    const start = performance.now();
    let raf = 0;
    let detentIndex = 0;
    const rotFrom = poseRef.current.rotation;

    const frame = (now: number) => {
      const t = Math.min(1, (now - start) / duration);
      let aperture = from + (to - from) * ease(t);
      if (state === "idle") {
        const phase = ((now - start) / BREATH_PERIOD) * Math.PI * 2;
        // Breath eases in after the settle so it never fights the tween.
        aperture += Math.sin(phase) * BREATH_AMPLITUDE * Math.min(1, (now - start) / 1200);
      }
      let rotation = rotFrom;
      if (state === "analysing") {
        const elapsed = now - start;
        detentIndex = Math.floor(elapsed / DETENT_INTERVAL);
        const within = elapsed - detentIndex * DETENT_INTERVAL;
        const step = EASE.shutter(Math.min(1, within / DETENT_DURATION));
        rotation = rotFrom + (detentIndex + step) * DETENT;
        rotationBase.current = rotFrom + (detentIndex + 1) * DETENT;
      }
      const next = { aperture, rotation };
      poseRef.current = next;
      setPose(next);
      if (t < 1 || state === "idle" || state === "analysing") raf = requestAnimationFrame(frame);
    };
    raf = requestAnimationFrame(frame);
    return () => cancelAnimationFrame(raf);
  }, [state, reduced]);

  return pose;
}
