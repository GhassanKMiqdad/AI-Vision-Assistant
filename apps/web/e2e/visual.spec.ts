import { test, expect, type Page } from "@playwright/test";
import { FIXTURE_PATH, type MockOptions } from "./mock-api";
import { LOCALES, open, settle } from "./helpers";

/**
 * Visual comparisons for the redesigned screens (baselines in `visual.spec.ts-snapshots/`).
 * Fixture data from `mock-api.ts`; no real model output. Runs in the pinned Playwright image
 * (see playwright.config.ts). After looking at a change:
 * `pnpm build && pnpm e2e:visual --update-snapshots`.
 */
test.use({ contextOptions: { reducedMotion: "reduce" }, timezoneId: "UTC" });

const VIEWPORTS = {
  desktop: [{ name: "1440", width: 1440, height: 900 }, { name: "820", width: 820, height: 1180 }],
  mobile: [{ name: "390", width: 390, height: 844 }, { name: "360", width: 360, height: 800 }],
} as const;

type Prefs = { theme?: "paper" | "obsidian"; highContrast?: boolean };

async function prefs(page: Page, p: Prefs) {
  await page.addInitScript((v) => localStorage.setItem("ava.prefs", JSON.stringify(v)), p);
}

async function shot(page: Page, name: string) {
  await page.mouse.move(0, 0);
  await page.evaluate(() => window.scrollTo(0, 0));
  await settle(page, 700);
  await expect(page).toHaveScreenshot(`${name}.png`, { animations: "disabled", caret: "hide", maxDiffPixelRatio: 0.01 });
}

async function askedSession(page: Page, lang: "ar" | "en", opts: MockOptions = {}) {
  await open(page, lang, "", { authed: true, ...opts });
  await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
  await page.waitForURL(/\/s\//);
  await page.getByTestId("action-describe").click();
  await expect(page.getByTestId("plate")).toBeVisible();
  await page.locator("#interview-field").fill(lang === "ar" ? "ماذا تقول اللافتة؟" : "What does the sign say?");
  await page.locator("#interview-field").press("Enter");
  await expect(page.getByTestId("turn")).toHaveCount(1);
  await expect(page.getByTestId("interview-submit")).toBeVisible();
}

for (const lang of LOCALES) {
  // Arabic in the dark theme, English in the light one: both languages and themes are covered.
  const theme = lang === "ar" ? "obsidian" : "paper";

  for (const which of [0, 1] as const) {
    test(`screens · ${lang} · ${theme} · viewport ${which}`, async ({ page }, info) => {
      const vp = VIEWPORTS[info.project.name as keyof typeof VIEWPORTS][which];
      const id = (s: string) => `${s}-${lang}-${vp.name}`;
      await page.setViewportSize({ width: vp.width, height: vp.height });
      await prefs(page, { theme });
      await open(page, lang, "/sign-in");
      await shot(page, id("sign-in"));
      await open(page, lang, "", { authed: true, seed: 3 });
      await expect(page.locator("#workspace-title")).toBeVisible();
      await shot(page, id("workspace"));
      await open(page, lang, "/history", { authed: true, seed: 5, seedPdf: 3, longContent: true });
      await expect(page.getByTestId("ledger-row")).toHaveCount(6);
      await shot(page, id("history"));
      await page.getByTestId("ledger-row").first().getByRole("link").click();
      await expect(page.getByTestId("page-thumb")).toHaveCount(3);
      await shot(page, id("session-pdf"));
      await open(page, lang, "/settings", { authed: true });
      await expect(page.getByTestId("sign-out")).toBeVisible();
      await shot(page, id("settings"));
    });
  }

  test(`session and conversation · ${lang}`, async ({ page }, info) => {
    const vp = VIEWPORTS[info.project.name as keyof typeof VIEWPORTS][0];
    await prefs(page, { theme });
    await askedSession(page, lang);
    await shot(page, `session-${lang}-${vp.name}`);
    await expect(page.getByTestId("interview")).toHaveScreenshot(`conversation-${lang}-${vp.name}.png`, { animations: "disabled", caret: "hide", maxDiffPixelRatio: 0.01 });
  });

  test(`high contrast, opposite theme · ${lang}`, async ({ page }, info) => {
    const vp = VIEWPORTS[info.project.name as keyof typeof VIEWPORTS][0];
    await prefs(page, { theme: theme === "paper" ? "obsidian" : "paper", highContrast: true });
    await open(page, lang, "", { authed: true, seed: 2, visionMode: "basic" });
    await expect(page.getByTestId("capability-notice")).toBeVisible();
    await shot(page, `workspace-contrast-${lang}-${vp.name}`);
  });

  test(`history when the server is unreachable · ${lang}`, async ({ page }, info) => {
    const vp = VIEWPORTS[info.project.name as keyof typeof VIEWPORTS][0];
    await prefs(page, { theme });
    await open(page, lang, "", { authed: true });
    await page.route("**/api/v1/sessions?**", (r) => r.abort("connectionrefused"));
    await page.goto(`/${lang}/history`);
    await expect(page.locator("main").getByRole("alert")).toBeVisible();
    await shot(page, `history-offline-${lang}-${vp.name}`);
  });
}
