"use client";

import { createContext, useContext, type ReactNode } from "react";
import type { Locale } from "./config";
import { dirFor } from "./config";
import type { Dictionary } from "./dictionaries";
import { getDictionary } from "./dictionaries";

interface I18nValue {
  locale: Locale;
  dir: "rtl" | "ltr";
  t: Dictionary;
}

const I18nContext = createContext<I18nValue | null>(null);

export function I18nProvider({ locale, children }: { locale: Locale; children: ReactNode }) {
  const value: I18nValue = { locale, dir: dirFor(locale), t: getDictionary(locale) };
  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}

export function useI18n(): I18nValue {
  const ctx = useContext(I18nContext);
  if (!ctx) throw new Error("useI18n must be used inside <I18nProvider>");
  return ctx;
}

/** Build a locale-prefixed href: `href("/history")` → `/ar/history`. */
export function useHref() {
  const { locale } = useI18n();
  return (path: string) => `/${locale}${path === "/" ? "" : path}`;
}
