import { test, expect } from "@playwright/test";
import { FIXTURE_PATH } from "./mock-api";
import { LOCALES, open } from "./helpers";

/**
 * With the animated iris running (no reduced motion) on a slow processor, uploads and page
 * changes must still finish. They used to hang: per-frame state updates starved React's
 * transitions.
 */
for (const lang of LOCALES) {
  test(`slow processor: upload opens the session, then history opens · ${lang}`, async ({ page }) => {
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Emulation.setCPUThrottlingRate", { rate: 8 });
    await open(page, lang, "", { authed: true });
    await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
    await page.waitForURL(/\/s\//, { timeout: 15_000 });
    await expect(page.getByTestId("interview")).toBeVisible();
    await page.locator(`a[href="/${lang}/history"]:visible`).first().click();
    await page.waitForURL(/\/history$/, { timeout: 15_000 });
  });
}
