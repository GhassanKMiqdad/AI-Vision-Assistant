import { test, expect } from "@playwright/test";
import { mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { FIXTURE_PATH } from "./mock-api";
import { LOCALES, open, settle } from "./helpers";

const OUT = resolve(__dirname, "screenshots");
mkdirSync(OUT, { recursive: true });

for (const lang of LOCALES) {
  test.describe(`screens · ${lang}`, () => {
    test("sign in", async ({ page }, info) => {
      await open(page, lang, "/sign-in");
      await expect(page.getByRole("heading", { level: 1 })).toBeVisible();
      await settle(page);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-sign-in.png` });
    });

    test("workspace", async ({ page }, info) => {
      await open(page, lang, "", { authed: true, seed: 3 });
      await expect(page.locator("#workspace-title")).toBeVisible();
      await settle(page, 2200);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-workspace.png` });
    });

    test("session with plate and interview", async ({ page }, info) => {
      await open(page, lang, "", { authed: true });
      await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
      await page.waitForURL(/\/s\//);
      await page.getByTestId("action-describe").click();
      await expect(page.getByTestId("plate")).toBeVisible();
      await page.locator("#interview-field").fill(lang === "ar" ? "ماذا تقول اللافتة؟" : "What does the sign say?");
      await page.locator("#interview-field").press("Enter");
      await expect(page.getByTestId("turn")).toHaveCount(1);
      await expect(page.getByTestId("turn").first()).not.toContainText(lang === "ar" ? "أبحث" : "Looking for");
      await page.getByTestId("annotations").getByRole("button").first().hover();
      await settle(page, 1000);
      await page.evaluate(() => window.scrollTo(0, 0));
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-session.png` });
      await page.getByTestId("plate").scrollIntoViewIfNeeded();
      await page.getByTestId("interview").scrollIntoViewIfNeeded();
      await settle(page, 400);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-session-interview.png` });
      await page.evaluate(() => window.scrollTo(0, 0));
      await page.getByTestId("explode").click();
      await settle(page, 1000);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-session-exploded.png` });
    });

    test("archive", async ({ page }, info) => {
      await open(page, lang, "/history", { authed: true, seed: 6 });
      await expect(page.getByTestId("ledger-row")).toHaveCount(6);
      await settle(page);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-archive.png` });
    });

    test("settings", async ({ page }, info) => {
      await open(page, lang, "/settings", { authed: true });
      await expect(page.getByRole("heading", { level: 1 })).toBeVisible();
      await settle(page);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-settings.png` });
    });

    test("basic mode in paper", async ({ page }, info) => {
      await page.addInitScript(() => localStorage.setItem("ava.prefs", JSON.stringify({ theme: "paper" })));
      await open(page, lang, "", { authed: true, visionMode: "basic" });
      await expect(page.getByTestId("capability-notice")).toBeVisible();
      await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
      await page.waitForURL(/\/s\//);
      await page.getByTestId("action-describe").click();
      await expect(page.getByTestId("stamp-basic").first()).toBeVisible();
      await settle(page, 1000);
      await page.screenshot({ path: `${OUT}/${info.project.name}-${lang}-session-basic-paper.png` });
    });
  });
}
