import { expect, type Page } from "@playwright/test";
import { mockApi, type MockOptions, type MockState } from "./mock-api";
import type { Language } from "../src/lib/api/types";

export const LOCALES: Language[] = ["ar", "en"];

export async function open(page: Page, lang: Language, path: string, opts: MockOptions = {}): Promise<MockState> {
  const state = await mockApi(page, lang, opts);
  await page.goto(`/${lang}${path}`);
  await expect(page.locator("html")).toHaveAttribute("lang", lang);
  await expect(page.locator("html")).toHaveAttribute("dir", lang === "ar" ? "rtl" : "ltr");
  return state;
}

/** Settle fonts and entrance animations before a screenshot. */
export async function settle(page: Page, ms = 900) {
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(ms);
}
