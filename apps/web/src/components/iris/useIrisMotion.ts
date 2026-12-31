"use client";

import { useEffect, useRef, useState } from "react";
import { APERTURE, BLADES, EASE, type IrisState } from "@/lib/iris";

export interface IrisPose {
  aperture: number;
  /** Radians. Positive is clockwise on screen in every locale. */
  rotation: number;
}

/**
 * The moving pose, kept outside React state on purpose. The idle breath never ends, and an
 * urgent state update on every frame keeps React from ever finishing a transition on a slow
 * device: uploads and page changes then hang. Drawing code subscribes and paints directly.
 */
export interface IrisMotion {
  current(): IrisPose;
  subscribe(paint: (pose: IrisPose) => void): () => void;
}

function createMotion(initial: IrisPose): IrisMotion & { set(pose: IrisPose): void } {
  let pose = initial;
  const painters = new Set<(pose: IrisPose) => void>();
  return {
    current: () => pose,
    set(next) {
      pose = next;
      painters.forEach((paint) => paint(next));
    },
    subscribe(paint) {
      painters.add(paint);
      paint(pose);
      return () => void painters.delete(paint);
    },
  };
}

export const restingPose = (state: IrisState): IrisPose => ({ aperture: APERTURE[state], rotation: 0 });

const DETENT = (Math.PI * 2) / BLADES;
const DETENT_INTERVAL = 760;
const DETENT_DURATION = 240;
const BREATH_PERIOD = 6000;
const BREATH_AMPLITUDE = 0.028;

/**
 * Drives the aperture with the token easings: shutter for ingest, settle for
 * everything else, a 6 s breath when idle and 1/7-turn detents while a real
 * request is in flight. Reduced motion holds the static pose for the state.
 */
export function useIrisMotion(state: IrisState, reduced: boolean): IrisMotion {
  const [motion] = useState(() => createMotion(restingPose(state)));
  const rotationBase = useRef(0);

  useEffect(() => {
    if (reduced) {
      const id = requestAnimationFrame(() => {
        motion.set({ aperture: APERTURE[state], rotation: rotationBase.current });
      });
      return () => cancelAnimationFrame(id);
    }

    const { aperture: from, rotation: rotFrom } = motion.current();
    const to = APERTURE[state];
    const duration = state === "ingest" ? 160 : 420;
    const ease = state === "ingest" ? EASE.shutter : EASE.settle;
    const start = performance.now();
    let raf = 0;
    let detentIndex = 0;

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
      motion.set({ aperture, rotation });
      if (t < 1 || state === "idle" || state === "analysing") raf = requestAnimationFrame(frame);
    };
    raf = requestAnimationFrame(frame);
    return () => cancelAnimationFrame(raf);
  }, [state, reduced, motion]);

  return motion;
}
