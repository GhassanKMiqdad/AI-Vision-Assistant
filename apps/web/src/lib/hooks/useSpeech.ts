"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import type { Language } from "@/lib/api/types";

export type SpeechStatus = "idle" | "speaking" | "paused";

export function speechSupported(): boolean {
  return typeof window !== "undefined" && "speechSynthesis" in window && "SpeechSynthesisUtterance" in window;
}

/** Voices load asynchronously in most browsers; re-read on `voiceschanged`. */
export function useVoices(): SpeechSynthesisVoice[] {
  const [voices, setVoices] = useState<SpeechSynthesisVoice[]>([]);
  useEffect(() => {
    if (!speechSupported()) return;
    const read = () => setVoices(window.speechSynthesis.getVoices());
    const id = window.setTimeout(read, 0);
    window.speechSynthesis.addEventListener("voiceschanged", read);
    return () => {
      window.clearTimeout(id);
      window.speechSynthesis.removeEventListener("voiceschanged", read);
    };
  }, []);
  return voices;
}

/** Preferred voice if it speaks the content language, otherwise the first that does. */
export function pickVoice(
  voices: SpeechSynthesisVoice[],
  lang: Language,
  preferredURI: string | null,
): SpeechSynthesisVoice | null {
  const speaks = (v: SpeechSynthesisVoice) => v.lang.toLowerCase().replace("_", "-").startsWith(lang);
  const preferred = preferredURI ? voices.find((v) => v.voiceURI === preferredURI) : undefined;
  if (preferred && speaks(preferred)) return preferred;
  return voices.find((v) => speaks(v) && v.localService) ?? voices.find(speaks) ?? null;
}

export function useSpeech(rate: number, preferredURI: string | null) {
  const voices = useVoices();
  const [status, setStatus] = useState<SpeechStatus>("idle");
  const utterance = useRef<SpeechSynthesisUtterance | null>(null);

  const stop = useCallback(() => {
    if (!speechSupported()) return;
    window.speechSynthesis.cancel();
    utterance.current = null;
    setStatus("idle");
  }, []);

  useEffect(() => stop, [stop]);

  /** Returns false when no voice for `lang` exists. */
  const speak = useCallback(
    (text: string, lang: Language): boolean => {
      if (!speechSupported()) return false;
      const voice = pickVoice(voices, lang, preferredURI);
      if (!voice) return false;
      window.speechSynthesis.cancel();
      const u = new SpeechSynthesisUtterance(text);
      u.voice = voice;
      u.lang = voice.lang;
      u.rate = rate;
      u.onend = () => {
        if (utterance.current === u) setStatus("idle");
      };
      u.onerror = () => {
        if (utterance.current === u) setStatus("idle");
      };
      utterance.current = u;
      window.speechSynthesis.speak(u);
      setStatus("speaking");
      return true;
    },
    [voices, preferredURI, rate],
  );

  const pause = useCallback(() => {
    window.speechSynthesis.pause();
    setStatus("paused");
  }, []);
  const resume = useCallback(() => {
    window.speechSynthesis.resume();
    setStatus("speaking");
  }, []);

  return { supported: speechSupported(), voices, status, speak, pause, resume, stop };
}
