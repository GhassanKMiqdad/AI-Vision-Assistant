"use client";

import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import styles from "./Notifier.module.css";

type Tone = "neutral" | "success" | "danger";
interface Toast {
  id: number;
  message: string;
  tone: Tone;
}
interface NotifierValue {
  /** Visible, transient status line (also read by screen readers). */
  notify: (message: string, tone?: Tone) => void;
  /** Screen-reader-only polite announcement (analysis states, new answers). */
  announce: (message: string) => void;
}

const NotifierContext = createContext<NotifierValue | null>(null);

export function NotifierProvider({ children }: { children: ReactNode }) {
  const [toast, setToast] = useState<Toast | null>(null);
  const [announcement, setAnnouncement] = useState("");
  const seq = useRef(0);
  const timer = useRef<number | undefined>(undefined);

  const notify = useCallback((message: string, tone: Tone = "neutral") => {
    seq.current += 1;
    setToast({ id: seq.current, message, tone });
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setToast(null), 4200);
  }, []);

  const announce = useCallback((message: string) => {
    // Clear first so repeating the same sentence is announced again.
    setAnnouncement("");
    window.setTimeout(() => setAnnouncement(message), 60);
  }, []);

  useEffect(() => () => window.clearTimeout(timer.current), []);

  return (
    <NotifierContext.Provider value={{ notify, announce }}>
      {children}
      <div className="sr-only" aria-live="polite" aria-atomic="true" data-testid="announcer">
        {announcement}
      </div>
      <div className={styles.dock} role="status" aria-live="polite">
        {toast && (
          <p key={toast.id} className={styles.toast} data-tone={toast.tone}>
            <span className={styles.tick} aria-hidden="true" />
            {toast.message}
          </p>
        )}
      </div>
    </NotifierContext.Provider>
  );
}

export function useNotifier(): NotifierValue {
  const ctx = useContext(NotifierContext);
  if (!ctx) throw new Error("useNotifier must be used inside <NotifierProvider>");
  return ctx;
}
