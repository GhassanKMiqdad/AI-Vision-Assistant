import { existsSync } from "node:fs";
import { defineConfig } from "@playwright/test";

const PORT = Number(process.env.E2E_PORT ?? 3100);
// Use an explicitly provided / preinstalled Chromium when present (dev containers);
// otherwise Playwright's own browser (`playwright install chromium`, as CI does).
const candidate = process.env.PW_CHROMIUM ?? "/opt/pw-browsers/chromium";
const executablePath = existsSync(candidate) ? candidate : undefined;

export default defineConfig({
  testDir: "./e2e",
  // Text is laid out differently by other browser builds and font stacks, so the visual
  // comparisons run only in the pinned image that made the baselines: `pnpm e2e:visual`
  // (CI: the "Web visual comparisons" job).
  testIgnore: process.env.E2E_VISUAL === "1" ? [] : ["**/visual.spec.ts"],
  timeout: 60_000,
  expect: { timeout: 10_000 },
  fullyParallel: true,
  workers: process.env.CI ? 2 : 3,
  reporter: [["list"]],
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    deviceScaleFactor: 1,
    launchOptions: executablePath ? { executablePath } : {},
    trace: "retain-on-failure",
  },
  projects: [
    { name: "desktop", use: { viewport: { width: 1440, height: 900 } } },
    { name: "mobile", use: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true } },
  ],
  webServer: {
    command: `node e2e/serve.mjs ${PORT}`,
    url: `http://127.0.0.1:${PORT}/en/sign-in`,
    reuseExistingServer: !process.env.CI,
    timeout: 240_000,
  },
});
