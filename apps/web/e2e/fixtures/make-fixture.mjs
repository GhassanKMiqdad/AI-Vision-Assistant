// Renders storefront.svg to storefront.jpg with the preinstalled Chromium.
// Usage: node e2e/fixtures/make-fixture.mjs
import { chromium } from "@playwright/test";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const svg = readFileSync(resolve(here, "storefront.svg"), "utf8");
const browser = await chromium.launch({ executablePath: process.env.PW_CHROMIUM ?? "/opt/pw-browsers/chromium" });
const page = await browser.newPage({ viewport: { width: 1600, height: 1200 }, deviceScaleFactor: 1 });
await page.setContent(
  `<link href="https://fonts.googleapis.com/css2?family=Noto+Naskh+Arabic:wght@500&display=block" rel="stylesheet"><style>html,body{margin:0}</style>${svg}`,
);
await page.waitForTimeout(800);
await page.screenshot({ path: resolve(here, "storefront.jpg"), type: "jpeg", quality: 82 });
await browser.close();
console.log("fixtures written");
