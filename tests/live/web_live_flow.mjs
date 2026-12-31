// Live end-to-end check: real browser → Next.js (production build) → real FastAPI → real AI engine.
// No mocks. Prerequisites (see tests/live/README.md):
//   * API on http://127.0.0.1:8000 (uvicorn ava_api.main:app), web on http://127.0.0.1:3100 (next start)
//   * an image with text at the path given as argv[2]
// Usage: node tests/live/web_live_flow.mjs /tmp/live.png [screenshotDir]
import { createRequire } from "node:module";
import { mkdirSync } from "node:fs";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright");

const BASE = process.env.AVA_WEB_URL ?? "http://127.0.0.1:3100";
const image = process.argv[2];
const shots = process.argv[3];
if (!image) throw new Error("usage: web_live_flow.mjs <image> [screenshotDir]");
if (shots) mkdirSync(shots, { recursive: true });

const step = (msg) => console.log(`✓ ${msg}`);
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const consoleErrors = [];
page.on("console", (m) => m.type() === "error" && consoleErrors.push(m.text()));

try {
  await page.goto(`${BASE}/en/sign-up`);
  await page.getByLabel("E-mail").fill(`live-${Date.now()}@example.com`);
  await page.getByLabel("Password", { exact: true }).fill("correct horse battery");
  await page.getByRole("button", { name: "Create account" }).click();
  await page.locator("#workspace-title").waitFor({ timeout: 15000 });
  step("signed up through the real API (httpOnly cookie session)");
  // The pre-sign-up session probe legitimately returns 401; judge console health from here on.
  consoleErrors.length = 0;

  await page.getByTestId("file-input").setInputFiles(image);
  await page.waitForURL(/\/en\/s\//, { timeout: 30000 });
  step(`uploaded → ${new URL(page.url()).pathname}`);

  await page.getByTestId("action-ocr").click();
  await page.getByTestId("plate").waitFor({ timeout: 60000 });
  await page.getByTestId("action-ocr").and(page.locator(':not([aria-busy="true"])')).waitFor({ timeout: 60000 });
  const plateText = await page.getByTestId("plate").innerText();
  if (!/Invoice/i.test(plateText)) throw new Error(`OCR text missing from plate:\n${plateText.slice(0, 400)}`);
  if (!/tesseract/i.test(plateText)) throw new Error("provenance (tesseract) not shown on plate");
  step("real Tesseract OCR result rendered on the plate with provenance");
  if (shots) await page.waitForTimeout(1500); // let focus-pull motion settle
  if (shots) await page.screenshot({ path: `${shots}/live-en-ocr.png`, fullPage: false });

  await page.getByTestId("action-describe").click();
  await page.waitForFunction(() => document.body.innerText.includes("No vision model"), null, { timeout: 60000 });
  step("describe ran in honest basic mode (no vision model configured)");

  await page.locator("#interview-field").fill("What does the text say?");
  await page.locator("#interview-field").press("Enter");
  await page.getByTestId("turn").first().waitFor({ timeout: 60000 });
  await page.waitForFunction(
    () => !document.querySelector('[data-testid="turn"]')?.textContent.includes("Looking for an answer"),
    null,
    { timeout: 60000 },
  );
  const turn = await page.getByTestId("turn").first().innerText();
  if (!/no vision model/i.test(turn)) throw new Error(`answer did not state its limitation:\n${turn}`);
  step("visual conversation answered honestly, grounded in extracted text");
  if (shots) await page.waitForTimeout(1500); // let focus-pull motion settle
  if (shots) await page.screenshot({ path: `${shots}/live-en-interview.png`, fullPage: false });

  await page.goto(`${BASE}/ar/history`);
  await page.getByTestId("ledger-row").first().waitFor({ timeout: 15000 });
  if ((await page.locator("html").getAttribute("dir")) !== "rtl") throw new Error("Arabic archive is not RTL");
  step("Arabic archive lists the session (RTL)");
  if (shots) await page.waitForTimeout(1500); // let focus-pull motion settle
  if (shots) await page.screenshot({ path: `${shots}/live-ar-archive.png`, fullPage: false });

  const relevant = consoleErrors.filter((e) => !/favicon|Download the React DevTools/i.test(e));
  if (relevant.length) throw new Error(`browser console errors:\n${relevant.join("\n")}`);
  step("no browser console errors");
  console.log("\nLIVE FLOW PASSED");
} finally {
  await browser.close();
}
