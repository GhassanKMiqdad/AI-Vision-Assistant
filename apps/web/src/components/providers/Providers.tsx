"use client";

import type { ReactNode } from "react";
import { MotionConfig } from "motion/react";
import { I18nProvider } from "@/i18n/I18nProvider";
import type { Locale } from "@/i18n/config";
import { useReducedMotion } from "@/lib/prefs";
import { AuthProvider } from "./AuthProvider";
import { CapabilitiesProvider } from "./CapabilitiesProvider";
import { NotifierProvider } from "./Notifier";

function Motion({ children }: { children: ReactNode }) {
  const reduced = useReducedMotion();
  return <MotionConfig reducedMotion={reduced ? "always" : "never"}>{children}</MotionConfig>;
}

export function Providers({ locale, children }: { locale: Locale; children: ReactNode }) {
  return (
    <I18nProvider locale={locale}>
      <Motion>
        <NotifierProvider>
          <CapabilitiesProvider>
            <AuthProvider>{children}</AuthProvider>
          </CapabilitiesProvider>
        </NotifierProvider>
      </Motion>
    </I18nProvider>
  );
}
