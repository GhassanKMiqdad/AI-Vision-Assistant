import { test, expect } from "@playwright/test";
import { FIXTURE_PATH, mockApi } from "./mock-api";
import { LOCALES, open } from "./helpers";
import en from "../src/i18n/en.json";
import ar from "../src/i18n/ar.json";

const DICT = { en, ar };

for (const lang of LOCALES) {
  const t = DICT[lang];

  test(`sign in → upload → describe → ask → archive → delete (${lang})`, async ({ page }) => {
    const errors: string[] = [];
    page.on("pageerror", (e) => errors.push(e.message));
    page.on("console", (m) => {
      if (m.type() === "error" && !/Failed to load resource/.test(m.text())) errors.push(m.text());
    });
    const state = await open(page, lang, "");

    // Unauthenticated visitors land on sign-in, keeping where they were going.
    await page.waitForURL(new RegExp(`/${lang}/sign-in`));
    await expect(page.locator("html")).toHaveAttribute("dir", lang === "ar" ? "rtl" : "ltr");
    await page.getByLabel(t.auth.email).fill("rana@example.com");
    await page.getByLabel(t.auth.password, { exact: true }).fill("wrong password!!");
    await page.getByRole("button", { name: t.auth.submitSignIn }).click();
    await expect(page.locator("form").getByRole("alert")).toContainText(t.auth.errors.credentials);
    await page.getByLabel(t.auth.password, { exact: true }).fill("correct horse battery");
    await page.getByRole("button", { name: t.auth.submitSignIn }).click();
    await expect(page.locator("#workspace-title")).toHaveText(t.workspace.title);

    // Client-side validation mirrors /capabilities.
    await page.getByTestId("file-input").setInputFiles({ name: "notes.txt", mimeType: "text/plain", buffer: Buffer.from("hello") });
    await expect(page.locator("main").getByRole("alert")).toContainText(t.validation.type.split("{")[0].trim());

    // Upload → session.
    await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
    await page.waitForURL(new RegExp(`/${lang}/s/`));
    await expect(page.getByRole("heading", { level: 1 })).toHaveText(lang === "ar" ? "واجهة مقهى" : "Café storefront");
    await expect(page.getByTestId("region-overlays")).toHaveCount(0);

    // Describe: the iris analyses only while the request is in flight.
    await page.getByTestId("action-describe").click();
    await expect(page.getByTestId("action-describe")).toHaveAttribute("aria-busy", "true");
    await expect(page.getByTestId("plate")).toBeVisible();
    await expect(page.getByTestId("action-describe")).not.toHaveAttribute("aria-busy", "true");
    await expect(page.getByTestId("announcer")).toContainText(t.plate.kinds.describe === "" ? "" : t.session.actions.describe);
    await expect(page.locator("[data-region]")).toHaveCount(5);

    // Annotation ↔ region linking via keyboard focus.
    const first = page.getByTestId("annotations").getByRole("button").first();
    await first.focus();
    await expect(page.locator('[data-region="o0"]')).toHaveAttribute("data-active", "true");
    await expect(first).toHaveAttribute("aria-pressed", "true");

    // Interview: Shift+Enter is a newline, Enter sends.
    const field = page.locator("#interview-field");
    await field.fill(lang === "ar" ? "ماذا تقول اللافتة؟" : "What does the sign say?");
    await field.press("Shift+Enter");
    await expect(page.getByTestId("turn")).toHaveCount(0);
    await field.press("Enter");
    await expect(page.getByTestId("turn")).toHaveCount(1);
    await expect(page.getByTestId("turn").first()).toContainText(lang === "ar" ? "مقهى لومن" : "CAFÉ LUMEN");
    await expect(page.getByTestId("turn").first()).toContainText("Q1");
    await expect(field).toHaveValue("");

    // Language switch preserves the path.
    const sessionPath = new URL(page.url()).pathname.replace(`/${lang}`, "");
    // Archive → delete with confirmation.
    await page.getByRole("navigation", { name: t.shell.navLabel }).getByRole("link", { name: t.shell.nav.archive }).click();
    await page.waitForURL(new RegExp(`/${lang}/history`));
    const row = page.getByTestId("ledger-row");
    await expect(row).toHaveCount(1);
    await row.getByRole("button", { name: new RegExp(t.archive.delete.split("{")[0].trim()) }).click();
    const dialog = page.getByRole("alertdialog");
    await expect(dialog).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(dialog).toBeHidden();
    await row.getByRole("button", { name: new RegExp(t.archive.delete.split("{")[0].trim()) }).click();
    await page.getByRole("alertdialog").getByRole("button", { name: t.archive.deleteConfirm }).click();
    await expect(page.getByTestId("archive-empty")).toBeVisible();
    expect(sessionPath).toMatch(/^\/s\//);
    expect(state.violations).toEqual([]);
    expect(errors).toEqual([]);
  });

  test(`a failed answer keeps the question and can be retried (${lang})`, async ({ page }) => {
    await open(page, lang, "", { authed: true, failNextMessage: true });
    await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
    await page.waitForURL(/\/s\//);
    await page.locator("#interview-field").fill("?");
    await page.locator("#interview-field").press("Enter");
    const turn = page.getByTestId("turn").first();
    await expect(turn.getByRole("alert")).toContainText(t.interview.failed);
    // Keyboard activation: on phones Playwright's scroll-into-view can park the button under the pinned stage.
    const retry = turn.getByRole("button", { name: t.interview.retry });
    await retry.focus();
    await retry.press("Enter");
    await expect(turn).not.toContainText(t.interview.failed);
    await expect(page.getByTestId("turn")).toHaveCount(1);
  });

  test(`basic mode is stated plainly (${lang})`, async ({ page }) => {
    await open(page, lang, "", { authed: true, visionMode: "basic" });
    await expect(page.getByTestId("capability-notice")).toContainText(t.capabilities.basicTitle);
    await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
    await page.waitForURL(/\/s\//);
    await page.getByTestId("action-describe").click();
    await expect(page.getByTestId("plate").getByTestId("stamp-basic")).toBeVisible();
    await expect(page.getByTestId("plate")).toContainText(t.plate.basicNote);
    // No boxes were returned, so none are drawn.
    await expect(page.locator('[data-region^="o"]')).toHaveCount(0);
  });

  test(`language switch keeps the current path (${lang})`, async ({ page }) => {
    await open(page, lang, "/history", { authed: true, seed: 2 });
    const other = lang === "ar" ? "en" : "ar";
    await page.getByRole("link", { name: t.shell.languageSwitchLabel }).click();
    await page.waitForURL(new RegExp(`/${other}/history`));
    await expect(page.locator("html")).toHaveAttribute("dir", other === "ar" ? "rtl" : "ltr");
  });
}

test("root redirects to Arabic by default", async ({ page }) => {
  await mockApi(page, "ar");
  await page.goto("/");
  await expect(page).toHaveURL(/\/ar(\/|$)/);
  await expect(page.locator("html")).toHaveAttribute("dir", "rtl");
});
