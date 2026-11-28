"use client";

import { useCallback, useSyncExternalStore } from "react";

export type ThemePref = "obsidian" | "paper";
export type MotionPref = "system" | "reduced" | "full";

export interface Prefs {
  theme: ThemePref;
  highContrast: boolean;
  motion: MotionPref;
  speechRate: number;
  /** SpeechSynthesisVoice.voiceURI, or null for automatic. */
  voiceURI: string | null;
}

export const PREFS_KEY = "ava.prefs";
export const DEFAULT_PREFS: Prefs = {
  theme: "obsidian",
  highContrast: false,
  motion: "system",
  speechRate: 1,
  voiceURI: null,
};

/**
 * Runs synchronously in <head> before first paint, so the stored theme,
 * contrast and motion preferences never flash. Keep it tiny and ES5.
 */
export const PREFS_SCRIPT = `(function(){try{var p=JSON.parse(localStorage.getItem(${JSON.stringify(
  PREFS_KEY,
)})||"{}");var d=document.documentElement;if(p.theme==="paper"||p.theme==="obsidian")d.setAttribute("data-theme",p.theme);if(p.highContrast)d.setAttribute("data-contrast","high");if(p.motion==="reduced")d.setAttribute("data-motion","reduced");else if(p.motion==="full")d.setAttribute("data-motion","full");}catch(e){}})();`;

function sanitize(raw: unknown): Prefs {
  const p = (raw && typeof raw === "object" ? raw : {}) as Partial<Prefs>;
  return {
    theme: p.theme === "paper" ? "paper" : "obsidian",
    highContrast: p.highContrast === true,
    motion: p.motion === "reduced" || p.motion === "full" ? p.motion : "system",
    speechRate:
      typeof p.speechRate === "number" && p.speechRate >= 0.5 && p.speechRate <= 2 ? p.speechRate : 1,
    voiceURI: typeof p.voiceURI === "string" ? p.voiceURI : null,
  };
}

let cache: Prefs | null = null;
const listeners = new Set<() => void>();

export function readPrefs(): Prefs {
  if (cache) return cache;
  try {
    cache = sanitize(JSON.parse(window.localStorage.getItem(PREFS_KEY) ?? "{}"));
  } catch {
    cache = { ...DEFAULT_PREFS };
  }
  return cache;
}

export function applyPrefs(p: Prefs): void {
  const d = document.documentElement;
  d.setAttribute("data-theme", p.theme);
  if (p.highContrast) d.setAttribute("data-contrast", "high");
  else d.removeAttribute("data-contrast");
  if (p.motion === "system") d.removeAttribute("data-motion");
  else d.setAttribute("data-motion", p.motion);
}

export function writePrefs(patch: Partial<Prefs>): Prefs {
  const next = sanitize({ ...readPrefs(), ...patch });
  cache = next;
  try {
    window.localStorage.setItem(PREFS_KEY, JSON.stringify(next));
  } catch {
    /* storage blocked: preference lasts for this page only */
  }
  applyPrefs(next);
  listeners.forEach((l) => l());
  return next;
}

function subscribe(fn: () => void) {
  listeners.add(fn);
  const onStorage = (e: StorageEvent) => {
    if (e.key === PREFS_KEY) {
      cache = null;
      applyPrefs(readPrefs());
      fn();
    }
  };
  window.addEventListener("storage", onStorage);
  return () => {
    listeners.delete(fn);
    window.removeEventListener("storage", onStorage);
  };
}

export function usePrefs(): [Prefs, (patch: Partial<Prefs>) => void] {
  const prefs = useSyncExternalStore(subscribe, readPrefs, () => DEFAULT_PREFS);
  const set = useCallback((patch: Partial<Prefs>) => {
    writePrefs(patch);
  }, []);
  return [prefs, set];
}

function subscribeReducedMotionQuery(fn: () => void) {
  const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
  mq.addEventListener("change", fn);
  return () => mq.removeEventListener("change", fn);
}

/** True when motion should collapse to ≤120 ms crossfades. */
export function useReducedMotion(): boolean {
  const [prefs] = usePrefs();
  const system = useSyncExternalStore(
    subscribeReducedMotionQuery,
    () => window.matchMedia("(prefers-reduced-motion: reduce)").matches,
    () => false,
  );
  if (prefs.motion === "reduced") return true;
  if (prefs.motion === "full") return false;
  return system;
}
