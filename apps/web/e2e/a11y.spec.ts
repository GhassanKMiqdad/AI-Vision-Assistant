import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { FIXTURE_PATH } from "./mock-api";
import { LOCALES, open, settle } from "./helpers";

async function audit(page: Page, label: string) {
  await settle(page, 600);
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  const blocking = results.violations.filter((v) => v.impact === "serious" || v.impact === "critical");
  const summary = blocking.map((v) => `${v.id} (${v.impact}): ${v.nodes.map((n) => n.target.join(" ")).slice(0, 4).join(" | ")}`);
  expect(summary, `${label}: serious/critical axe violations`).toEqual([]);
}

for (const lang of LOCALES) {
  test.describe(`accessibility · ${lang}`, () => {
    test("sign in", async ({ page }) => {
      await open(page, lang, "/sign-in");
      await audit(page, "sign-in");
    });
    test("sign up", async ({ page }) => {
      await open(page, lang, "/sign-up");
      await audit(page, "sign-up");
    });
    test("workspace", async ({ page }) => {
      await open(page, lang, "", { authed: true, seed: 2, visionMode: "basic" });
      await expect(page.locator("#workspace-title")).toBeVisible();
      await audit(page, "workspace");
    });
    test("session with plate", async ({ page }) => {
      await open(page, lang, "", { authed: true });
      await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
      await page.waitForURL(/\/s\//);
      await page.getByTestId("action-describe").click();
      await expect(page.getByTestId("plate")).toBeVisible();
      await page.locator("#interview-field").fill("?");
      await page.locator("#interview-field").press("Enter");
      await expect(page.getByTestId("turn")).toHaveCount(1);
      await audit(page, "session");
      await page.getByTestId("explode").click();
      await audit(page, "session exploded");
    });
    test("archive", async ({ page }) => {
      await open(page, lang, "/history", { authed: true, seed: 4 });
      await expect(page.getByTestId("ledger-row").first()).toBeVisible();
      await audit(page, "archive");
    });
    test("settings (paper, high contrast)", async ({ page }) => {
      await page.addInitScript(() => localStorage.setItem("ava.prefs", JSON.stringify({ theme: "paper", highContrast: true })));
      await open(page, lang, "/settings", { authed: true });
      await expect(page.locator("html")).toHaveAttribute("data-contrast", "high");
      await audit(page, "settings");
    });
  });
}
