import { describe, expect, it } from "vitest";
import ar from "./ar.json";
import en from "./en.json";
import { dirFor, isLocale, stripLocale, swapLocaleInPath } from "./config";
import { plural } from "./format";

function keys(obj: unknown, prefix = ""): string[] {
  if (Array.isArray(obj)) return [`${prefix}[]`];
  if (obj && typeof obj === "object") {
    // Plural objects are allowed to differ: Arabic has six CLDR forms, English two.
    const o = obj as Record<string, unknown>;
    if ("other" in o && Object.values(o).every((v) => typeof v === "string")) return [`${prefix}{plural}`];
    return Object.entries(o).flatMap(([k, v]) => keys(v, prefix ? `${prefix}.${k}` : k));
  }
  return [prefix];
}

describe("i18n", () => {
  it("sets direction per locale", () => {
    expect(dirFor("ar")).toBe("rtl");
    expect(dirFor("en")).toBe("ltr");
  });

  it("recognises only supported locales", () => {
    expect(isLocale("ar")).toBe(true);
    expect(isLocale("en")).toBe(true);
    expect(isLocale("fr")).toBe(false);
    expect(isLocale(undefined)).toBe(false);
  });

  it("swaps the locale while preserving the path", () => {
    expect(swapLocaleInPath("/ar/s/123", "en")).toBe("/en/s/123");
    expect(swapLocaleInPath("/en", "ar")).toBe("/ar");
    expect(swapLocaleInPath("/history", "ar")).toBe("/ar/history");
    expect(stripLocale("/ar/history")).toBe("/history");
    expect(stripLocale("/en")).toBe("/");
  });

  it("has the same keys in Arabic and English", () => {
    expect(keys(ar).sort()).toEqual(keys(en).sort());
  });

  it("has no empty strings", () => {
    const empty = (o: unknown): boolean =>
      typeof o === "string" ? o.trim() === "" : o && typeof o === "object" ? Object.values(o).some(empty) : false;
    expect(empty(ar)).toBe(false);
    expect(empty(en)).toBe(false);
  });

  it("selects Arabic plural forms", () => {
    expect(plural("ar", ar.archive.analyses, 1)).toBe("لوحة واحدة");
    expect(plural("ar", ar.archive.analyses, 2)).toBe("لوحتان");
    expect(plural("ar", ar.archive.analyses, 3)).toMatch(/^[3٣] لوحات$/);
    expect(plural("ar", ar.archive.analyses, 11)).toMatch(/لوحة$/);
    expect(plural("en", en.archive.analyses, 1)).toBe("1 plate");
    expect(plural("en", en.archive.analyses, 5)).toBe("5 plates");
  });
});
