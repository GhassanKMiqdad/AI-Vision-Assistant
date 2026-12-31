import type { Metadata } from "next";
import { isLocale } from "./config";
import { getDictionary, type Dictionary } from "./dictionaries";

/** Per-page <title> in the route's language. */
export async function titleFor(
  params: Promise<{ locale: string }>,
  pick: (t: Dictionary) => string,
): Promise<Metadata> {
  const { locale } = await params;
  if (!isLocale(locale)) return {};
  return { title: pick(getDictionary(locale)) };
}
