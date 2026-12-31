import type { Locale } from "./config";

/** `fmt("Hello {name}", { name: "Rana" })` */
export function fmt(template: string, vars: Record<string, string | number> = {}): string {
  return template.replace(/\{(\w+)\}/g, (m, key: string) => (key in vars ? String(vars[key]) : m));
}

export type PluralForms = { other: string } & Partial<Record<Intl.LDMLPluralRule, string>>;

/** CLDR-aware plural selection (Arabic has six forms). */
export function plural(locale: Locale, forms: PluralForms, n: number): string {
  const rule = new Intl.PluralRules(locale).select(n);
  const template = forms[rule] ?? forms.other;
  return fmt(template, { n: formatNumber(locale, n) });
}

/** Plural selection for technical counts: CLDR form of the locale, Western digits. */
export function techPlural(locale: Locale, forms: PluralForms, n: number): string {
  const rule = new Intl.PluralRules(locale).select(n);
  const template = forms[rule] ?? forms.other;
  return fmt(template, { n: techNumber(n) });
}

/** Prose numbers follow the locale. */
export function formatNumber(locale: Locale, n: number): string {
  return new Intl.NumberFormat(locale === "ar" ? "ar" : "en").format(n);
}

/** Technical metadata always uses Western digits (CREATIVE_DIRECTION §3.3). */
export function techNumber(n: number, digits = 0): string {
  return n.toLocaleString("en-US", { maximumFractionDigits: digits, minimumFractionDigits: digits, useGrouping: false });
}

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes < 0) return "—";
  if (bytes < 1024) return `${bytes} B`;
  const units = ["KB", "MB", "GB"];
  let v = bytes / 1024;
  let i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return `${v >= 10 ? v.toFixed(0) : v.toFixed(1)} ${units[i]}`;
}

/** `2026-11-28 · 09:30` in the viewer's time zone, Western digits. */
export function techDate(iso: string, withTime = true): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "—";
  const p = (x: number) => String(x).padStart(2, "0");
  const date = `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
  return withTime ? `${date} · ${p(d.getHours())}:${p(d.getMinutes())}` : date;
}

/** Long, prose-style date in the interface language. */
export function proseDate(locale: Locale, iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "—";
  return new Intl.DateTimeFormat(locale === "ar" ? "ar" : "en-GB", { day: "numeric", month: "long", year: "numeric" }).format(d);
}

/** Catalogue code derived from the session id: stable, honest, not a sequence. */
export function catalogueCode(id: string): string {
  return id.replace(/[^0-9a-f]/gi, "").slice(0, 4).toUpperCase() || "----";
}

export function pad2(n: number): string {
  return String(n).padStart(2, "0");
}
