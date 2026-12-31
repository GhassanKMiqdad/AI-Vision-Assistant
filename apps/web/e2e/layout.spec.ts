import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { FIXTURE_PATH } from "./mock-api";
import { LOCALES, open, settle } from "./helpers";
import en from "../src/i18n/en.json";
import ar from "../src/i18n/ar.json";

/** Layout and reliability contracts of the redesign that pixels alone don't prove. */
const DICT = { en, ar };
const phoneOnly = (name: string) => test.skip(name !== "mobile", "phone layout");
const desktopOnly = (name: string) => test.skip(name !== "desktop", "one project is enough");

async function noSidewaysScroll(page: Page, label: string) {
  const [scroll, client] = await page.evaluate(() => [document.documentElement.scrollWidth, document.documentElement.clientWidth]);
  expect(scroll, `${label}: page must not scroll sideways`).toBeLessThanOrEqual(client);
}

async function blockingAxe(page: Page) {
  const r = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  return r.violations.filter((v) => v.impact === "serious" || v.impact === "critical").map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(" ")).slice(0, 3).join(" | ")}`);
}

async function describe(page: Page) {
  await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
  await page.waitForURL(/\/s\//);
  await page.getByTestId("action-describe").click();
  await expect(page.getByTestId("plate")).toBeVisible();
}

test("stored theme survives hydration, without mismatches", async ({ page }, info) => {
  desktopOnly(info.project.name);
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(e.message));
  await page.addInitScript(() => localStorage.setItem("ava.prefs", JSON.stringify({ theme: "paper", highContrast: true })));
  // The mismatch was a race (about one load in ten), so load repeatedly.
  for (let i = 0; i < 6; i++) {
    for (const path of ["", "/history", "/settings"]) {
      await open(page, "en", path, { authed: true, seed: 2 });
      await page.waitForTimeout(150);
      await expect(page.locator("html")).toHaveAttribute("data-theme", "paper");
      await expect(page.locator("html")).toHaveAttribute("data-contrast", "high");
    }
  }
  expect(errors).toEqual([]);
});

for (const lang of LOCALES) {
  const t = DICT[lang];

  for (const size of [{ width: 360, height: 800 }, { width: 390, height: 844 }]) {
    test(`upload actions are on screen without scrolling at ${size.width}×${size.height} (${lang})`, async ({ page }, info) => {
      phoneOnly(info.project.name);
      await page.setViewportSize(size);
      await open(page, lang, "", { authed: true, seed: 3, visionMode: "basic" });
      const nav = await page.getByTestId("bottom-nav").boundingBox();
      for (const id of ["action-choose", "action-capture", "action-pdf"]) {
        const box = await page.getByTestId(id).boundingBox();
        expect(box, id).not.toBeNull();
        expect(box!.y, id).toBeGreaterThanOrEqual(0);
        expect(box!.y + box!.height, `${id} above the bottom navigation`).toBeLessThanOrEqual(nav!.y);
        expect(box!.height, `${id} touch target`).toBeGreaterThanOrEqual(44);
      }
    });
  }

  test(`bottom navigation is labelled and marks the current page (${lang})`, async ({ page }, info) => {
    phoneOnly(info.project.name);
    await open(page, lang, "/history", { authed: true, seed: 2 });
    const links = page.getByTestId("bottom-nav").getByRole("link");
    await expect(links).toHaveCount(3);
    await expect(links).toHaveText([t.shell.nav.workspace, t.shell.nav.archive, t.shell.nav.settings]);
    await expect(links.nth(1)).toHaveAttribute("aria-current", "page");
    for (const l of await links.all()) expect((await l.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  });

  test(`200% text and long content never scroll sideways (${lang})`, async ({ page }, info) => {
    phoneOnly(info.project.name);
    await page.setViewportSize({ width: 360, height: 800 });
    await page.addInitScript(() => {
      const apply = () => document.documentElement?.style.setProperty("font-size", "200%");
      document.addEventListener("DOMContentLoaded", apply);
    });
    for (const path of ["", "/history", "/settings", "/sign-in"]) {
      await open(page, lang, path, { authed: path !== "/sign-in", seed: 4, seedPdf: 3, longContent: true });
      await page.evaluate(() => document.documentElement.style.setProperty("font-size", "200%"));
      await expect(page.getByRole("heading", { level: 1 })).toBeVisible();
      await settle(page, 300);
      await noSidewaysScroll(page, path || "/");
    }
  });

  test(`the composer stays usable above an on-screen keyboard (${lang})`, async ({ page }, info) => {
    phoneOnly(info.project.name);
    await open(page, lang, "", { authed: true });
    await describe(page);
    await page.setViewportSize({ width: 390, height: 500 });
    const field = page.locator("#interview-field");
    await field.focus();
    await field.scrollIntoViewIfNeeded();
    await settle(page, 400);
    for (const target of [field, page.getByTestId("interview-submit")]) {
      const box = (await target.boundingBox())!;
      expect(box.y).toBeGreaterThanOrEqual(0);
      expect(box.y + box.height).toBeLessThanOrEqual(500);
      // Nothing (pinned stage, bottom navigation) covers it.
      const covered = await target.evaluate((el) => {
        const r = el.getBoundingClientRect();
        const hit = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2);
        return !(hit && (el === hit || el.contains(hit)));
      });
      expect(covered).toBe(false);
    }
  });

  test(`documents: pages, page-specific boxes and scope (${lang})`, async ({ page }) => {
    await open(page, lang, "/history", { authed: true, seedPdf: 3 });
    await page.getByTestId("ledger-row").first().getByRole("link").click();
    await expect(page.getByTestId("page-thumb")).toHaveCount(3);
    const regions = page.locator('[data-testid="region-overlays"] [data-region]');
    await expect(regions).toHaveCount(3);
    const first = await regions.first().getAttribute("data-region");
    await page.getByTestId("page-thumb").nth(1).click();
    await expect(page.getByTestId("page-thumb").nth(1)).toHaveAttribute("aria-current", "page");
    await expect(regions).toHaveCount(3);
    expect(await regions.first().getAttribute("data-region")).not.toBe(first);
    await expect(page.getByTestId("plate-scope")).toContainText("1");
    await noSidewaysScroll(page, "document session");
    await settle(page, 400);
    expect(await blockingAxe(page)).toEqual([]);
  });

  test(`inspect: boxes stay glued to the image while zooming, and the image is never mirrored (${lang})`, async ({ page }) => {
    await open(page, lang, "", { authed: true });
    await describe(page);
    await page.getByTestId("inspect").click();
    const plane = page.getByTestId("inspect-plane");
    await expect(plane).toBeVisible();
    await settle(page, 500);
    const relative = async () => {
      const img = (await page.getByTestId("inspect-img").boundingBox())!;
      const box = (await page.getByTestId("inspect-view").locator('[data-region="o0"]').boundingBox())!;
      return { x: (box.x - img.x) / img.width, y: (box.y - img.y) / img.height, w: box.width / img.width };
    };
    const before = await relative();
    expect(before.x).toBeCloseTo(0.2375, 1); // The fixture's own coordinates, also in RTL.
    await page.getByTestId("zoom-in").click();
    await page.getByTestId("zoom-in").click();
    await settle(page, 500);
    const after = await relative();
    expect(after.x).toBeCloseTo(before.x, 2);
    expect(after.y).toBeCloseTo(before.y, 2);
    expect(after.w).toBeCloseTo(before.w, 2);
    expect(await blockingAxe(page)).toEqual([]);
    await page.getByTestId("inspect-close").click();
    await expect(page.getByTestId("inspect-view")).toBeHidden();
  });

  test(`sign-out that the server refuses is reported, and reload shows the truth (${lang})`, async ({ page }, info) => {
    desktopOnly(info.project.name);
    await open(page, lang, "/settings", { authed: true, failLogout: "server" });
    await page.getByTestId("sign-out").click();
    await expect(page.getByTestId("sign-out-failed")).toBeVisible();
    await page.reload();
    await expect(page.getByTestId("sign-out")).toBeVisible(); // still signed in on the server, and shown as such
  });

  test(`password recovery states what really happened (${lang})`, async ({ page }, info) => {
    desktopOnly(info.project.name);
    await open(page, lang, "/sign-in", { emailDelivery: "outbox" });
    await page.getByTestId("forgot-link").click();
    await page.getByLabel(t.auth.email).fill("rana@example.com");
    await page.locator("form").getByRole("button").first().click();
    await expect(page.getByTestId("delivery-outbox")).toBeVisible();
    await expect(page.getByTestId("delivery-smtp")).toHaveCount(0);
    expect(await blockingAxe(page)).toEqual([]);
    await open(page, lang, "/forgot-password", { emailDelivery: "disabled" });
    await expect(page.getByTestId("recovery-disabled")).toBeVisible();
  });
}
