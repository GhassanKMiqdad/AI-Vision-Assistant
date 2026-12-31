import type { Metadata, Viewport } from "next";
import { notFound } from "next/navigation";
import "../globals.css";
import { fontVariables } from "../fonts";
import { dirFor, isLocale, locales } from "@/i18n/config";
import { getDictionary } from "@/i18n/dictionaries";
import { PREFS_SCRIPT } from "@/lib/prefs";
import { Providers } from "@/components/providers/Providers";

export const dynamicParams = false;

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export async function generateMetadata({ params }: LayoutProps<"/[locale]">): Promise<Metadata> {
  const { locale } = await params;
  if (!isLocale(locale)) return {};
  const t = getDictionary(locale);
  return {
    title: { default: t.meta.title, template: `%s — ${t.meta.title}` },
    description: t.meta.description,
    alternates: { languages: { ar: "/ar", en: "/en" } },
    robots: { index: false, follow: false },
  };
}

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: [
    { media: "(prefers-color-scheme: dark)", color: "#0A0C0F" },
    { media: "(prefers-color-scheme: light)", color: "#F3F1EC" },
  ],
};

export default async function LocaleLayout({ children, params }: LayoutProps<"/[locale]">) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  return (
    <html lang={locale} dir={dirFor(locale)} data-theme="obsidian" className={fontVariables} suppressHydrationWarning>
      <body>
        {/*
          Applies the stored theme / contrast / motion before first paint (no flash). It sits first in
          <body>, not in an explicit <head>: when a <head> child arrives late from the stream, React
          re-enters <head>, loses its place, reports a mismatch (#418) and rebuilds <html>, which
          drops these attributes. e2e: "stored theme survives hydration".
        */}
        <script dangerouslySetInnerHTML={{ __html: PREFS_SCRIPT }} />
        <Providers locale={locale}>{children}</Providers>
      </body>
    </html>
  );
}
