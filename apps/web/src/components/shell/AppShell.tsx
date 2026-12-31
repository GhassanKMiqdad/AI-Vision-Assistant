"use client";

import { useEffect, type ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { BottomNav, InstrumentBar } from "./InstrumentBar";
import { CapabilityNotice } from "./CapabilityNotice";
import { RequireAuth } from "./RequireAuth";
import { IrisStateProvider } from "./IrisStateContext";
import styles from "./AppShell.module.css";

const TYPING = "input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]), textarea, select";

/** An on-screen keyboard takes well over this much height; browser toolbars take less. */
const KEYBOARD_MIN_PX = 150;

/**
 * `html[data-typing]` while a text field has focus **and** the on-screen keyboard is open
 * (the visual viewport shrank): phones then hide the bottom nav. Focus alone isn't enough:
 * dismissing the keyboard keeps focus, and the navigation must come back.
 */
function useTypingFlag() {
  useEffect(() => {
    const d = document.documentElement;
    const vv = window.visualViewport;
    const tallest = new Map<number, number>(); // per width, so rotation isn't mistaken for a keyboard
    const update = () => {
      const width = window.innerWidth;
      const height = vv ? vv.height * vv.scale : window.innerHeight;
      const full = Math.max(tallest.get(width) ?? 0, height, window.innerHeight);
      tallest.set(width, full);
      const el = document.activeElement;
      const typing = el instanceof HTMLElement && el.matches(TYPING) && full - height > KEYBOARD_MIN_PX;
      d.toggleAttribute("data-typing", typing);
    };
    const later = () => window.setTimeout(update, 0);
    update();
    document.addEventListener("focusin", update);
    document.addEventListener("focusout", later);
    window.addEventListener("resize", update);
    vv?.addEventListener("resize", update);
    return () => {
      document.removeEventListener("focusin", update);
      document.removeEventListener("focusout", later);
      window.removeEventListener("resize", update);
      vv?.removeEventListener("resize", update);
      d.removeAttribute("data-typing");
    };
  }, []);
}

export function AppShell({ children }: { children: ReactNode }) {
  const { t } = useI18n();
  useTypingFlag();
  return (
    <IrisStateProvider>
      <a href="#main" className={styles.skip}>
        {t.shell.skip}
      </a>
      <InstrumentBar />
      <CapabilityNotice />
      <main id="main" tabIndex={-1} className={styles.main}>
        <RequireAuth>{children}</RequireAuth>
      </main>
      <BottomNav />
    </IrisStateProvider>
  );
}
