import { test, expect, type Locator, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { FIXTURE_PATH, type MockOptions } from "./mock-api";
import { LOCALES, open, settle } from "./helpers";
import en from "../src/i18n/en.json";
import ar from "../src/i18n/ar.json";

const DICT = { en, ar };
const OUT = resolve(__dirname, "screenshots");
mkdirSync(OUT, { recursive: true });

const TASK = {
  en: "What does the sign say, and is the photo too dark to read it?",
  ar: "ماذا تقول اللافتة، وهل الصورة أدكن من أن تُقرأ؟",
};

async function audit(page: Page, label: string) {
  await expect(page).toHaveTitle(/\S/); // streamed metadata lands after client navigation
  await settle(page, 400);
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  const blocking = results.violations.filter((v) => v.impact === "serious" || v.impact === "critical");
  const summary = blocking.map((v) => `${v.id} (${v.impact}): ${v.nodes.map((n) => n.target.join(" ")).slice(0, 4).join(" | ")}`);
  expect(summary, `${label}: serious/critical axe violations`).toEqual([]);
}

async function openSession(page: Page, lang: "ar" | "en", opts: MockOptions) {
  const state = await open(page, lang, "", { authed: true, ...opts });
  await page.getByTestId("file-input").setInputFiles(FIXTURE_PATH);
  await page.waitForURL(/\/s\//);
  await expect(page.getByTestId("interview")).toBeVisible();
  return state;
}

/** Scroll so `locator` sits just below the stage, which phones pin at the top. */
async function showBelowStage(locator: Locator) {
  await locator.evaluate((el) => {
    const stage = document.querySelector("main section");
    const r = stage?.getBoundingClientRect();
    // Phones pin the full-width stage over the reading column; desktop keeps it beside it.
    const pinned = stage && r && getComputedStyle(stage).position === "sticky" && r.width > innerWidth * 0.8 ? r.bottom : 72;
    window.scrollBy(0, el.getBoundingClientRect().top - pinned - 12);
  });
}

/** Activate a control from the keyboard (also proves it is keyboard operable). */
async function tap(locator: Locator) {
  await locator.focus();
  await locator.press("Enter");
}

async function runTask(page: Page, lang: "ar" | "en") {
  await page.getByTestId("mode-agent").check();
  const field = page.locator("#interview-field");
  await field.fill(TASK[lang]);
  await field.press("Enter");
}

for (const lang of LOCALES) {
  const t = DICT[lang];

  test.describe(`agent · ${lang}`, () => {
    test("unavailable: Agent is disabled with how to enable it", async ({ page }) => {
      const state = await openSession(page, lang, {});
      await expect(page.getByTestId("mode-ask")).toBeChecked();
      await expect(page.getByTestId("mode-agent")).toBeDisabled();
      const note = page.getByTestId("agent-unavailable");
      await expect(note).toContainText("AVA_AGENT_PROVIDER=ollama");
      await expect(note).toContainText(lang === "ar" ? "نموذج محلي" : "local model");
      await expect(page.getByRole("switch")).toHaveCount(0);
      expect(state.agentRequests).toEqual([]);
      await audit(page, "agent unavailable");
    });

    test("a three-tool run ends in a stamped answer and refreshes the session", async ({ page }) => {
      const state = await openSession(page, lang, { agentMode: "live" });
      await expect(page.getByTestId("plate")).toHaveCount(0);
      await expect(page.getByTestId("allow-write")).toHaveCount(0);
      await page.getByTestId("mode-agent").check();
      await expect(page.getByTestId("allow-write")).not.toBeChecked();
      await page.locator("#interview-field").fill(TASK[lang]);
      await page.locator("#interview-field").press("Enter");

      const turn = page.getByTestId("turn").last();
      await expect(turn.getByTestId("agent-stamp")).toBeVisible();
      await expect(turn.getByTestId("agent-stamp")).toContainText(lang === "ar" ? "3 أدوات" : "3 tools");
      await expect(turn.getByTestId("agent-stamp")).toContainText("3.2 s");
      await expect(turn.getByTestId("agent-stamp")).toContainText("qwen2.5:7b-instruct");
      await expect(turn).toContainText(lang === "ar" ? "مقهى لومن" : "CAFÉ LUMEN");
      await expect(page.getByTestId("agent-trace")).toHaveCount(0);
      expect(state.agentRequests).toEqual([{ task: TASK[lang], language: lang, allow_write: false }]);

      // read_text created an OCR analysis: the refreshed session shows its plate.
      await expect(page.getByTestId("plate")).toBeVisible();
      await expect(page.getByTestId("announcer")).toContainText(lang === "ar" ? "أنهى الوكيل" : "The agent finished");

      // Execution log: three tool calls, results in LTR mono blocks.
      const toggle = turn.getByTestId("agent-log-toggle");
      await expect(toggle).toHaveAttribute("aria-expanded", "false");
      await tap(toggle);
      await expect(toggle).toHaveAttribute("aria-expanded", "true");
      const log = turn.getByTestId("agent-log");
      await expect(log.locator("li[data-status=done]")).toHaveCount(3);
      await expect(log).toContainText(t.agent.tools.read_text);
      await expect(log).toContainText(t.agent.tools.zoom_and_read);
      await expect(log).toContainText("x 0.24 · y 0.12 · 0.52×0.14");
      await expect(log.locator("pre").first()).toHaveAttribute("dir", "ltr");
      await audit(page, "agent answer with log");
      await showBelowStage(turn);
      await settle(page, 300);
      await page.screenshot({ path: `${OUT}/${test.info().project.name}-${lang}-session-agent.png` });
    });

    test("live trace: detents in flight, iris analysing, then the answer", async ({ page }) => {
      await openSession(page, lang, { agentMode: "live", paceAgent: { delayMs: 220, holdTerminal: true } });
      const bannerIris = page.getByRole("banner").locator("svg[data-state]").first();
      await runTask(page, lang);
      const trace = page.getByTestId("agent-trace");
      await expect(trace).toBeVisible();
      await expect(bannerIris).toHaveAttribute("data-state", "analysing");
      const detents = trace.getByTestId("detent");
      await expect(detents).toHaveCount(3);
      await expect(detents.nth(0)).toHaveAttribute("data-status", "done");
      await expect(detents.nth(2)).toContainText(t.agent.tools.zoom_and_read);
      await expect(page.getByTestId("interview-submit")).toBeDisabled();
      await expect(page.getByTestId("action-describe")).toBeDisabled();
      await expect(page.getByTestId("agent-cancel")).toBeVisible();
      await audit(page, "agent running");
      await showBelowStage(trace);
      await settle(page, 300);
      await page.screenshot({ path: `${OUT}/${test.info().project.name}-${lang}-session-agent-running.png` });

      await page.evaluate(() => (window as unknown as { __releaseAgent: () => void }).__releaseAgent());
      await expect(page.getByTestId("agent-stamp")).toBeVisible();
      await expect(trace).toHaveCount(0);
      await expect(bannerIris).not.toHaveAttribute("data-state", "analysing");
    });

    test("a tool error is shown in the log and the run still answers", async ({ page }) => {
      await openSession(page, lang, { agentMode: "live", agentScenarios: ["tool_error"] });
      await runTask(page, lang);
      const turn = page.getByTestId("turn").last();
      await expect(turn.getByTestId("agent-stamp")).toContainText(lang === "ar" ? "أداتان" : "2 tools");
      await tap(turn.getByTestId("agent-log-toggle"));
      const log = turn.getByTestId("agent-log");
      await expect(log.locator("li[data-status=error]")).toHaveCount(1);
      await expect(log.locator("li[data-status=error]")).toContainText("invalid_arguments");
      await expect(log.locator("li[data-status=error]")).toContainText("The region is too small to read.");
      await expect(log.locator("li[data-status=done]")).toHaveCount(1);
    });

    test("a model error stores a failed answer that can be retried", async ({ page }) => {
      await openSession(page, lang, { agentMode: "live", agentScenarios: ["model_error"] });
      await runTask(page, lang);
      const first = page.getByTestId("turn").first();
      await expect(first.getByRole("alert")).toContainText(t.agent.failed);
      await expect(first.getByRole("alert")).toContainText(t.errors.provider_timeout);
      await audit(page, "agent failed");
      await tap(first.getByRole("button", { name: t.agent.retry }));
      await expect(page.getByTestId("turn")).toHaveCount(2);
      await expect(page.getByTestId("turn").last().getByTestId("agent-stamp")).toBeVisible();
    });

    test("allow changes sends allow_write and the new tags appear", async ({ page }) => {
      const state = await openSession(page, lang, { agentMode: "live" });
      await page.getByTestId("mode-agent").check();
      await page.getByTestId("allow-write").check();
      await expect(page.getByTestId("allow-write")).toBeChecked();
      await page.locator("#interview-field").fill(TASK[lang]);
      await page.locator("#interview-field").press("Enter");
      await expect(page.getByTestId("turn").last().getByTestId("agent-stamp")).toContainText(lang === "ar" ? "4 أدوات" : "4 tools");
      expect(state.agentRequests[0].allow_write).toBe(true);
      await expect(page.locator("main header").first()).toContainText(lang === "ar" ? "مفتوح" : "open");
    });

    test("503 before streaming and cancel while connecting keep the task with a retry", async ({ page }) => {
      await openSession(page, lang, { agentMode: "live" });
      // Hold the POST so the run is still connecting when cancelled.
      let held = 0;
      await page.route("**/api/v1/sessions/*/agent/runs", async (route) => {
        if (route.request().method() !== "POST") return route.fallback();
        held += 1;
        if (held === 1) return; // never answered: cancelled by the client
        return route.fulfill({
          status: 503,
          contentType: "application/json",
          body: JSON.stringify({ error: { code: "provider_unavailable", message: "x", details: null, request_id: "r" } }),
        });
      });
      await runTask(page, lang);
      await tap(page.getByTestId("agent-cancel"));
      await expect(page.getByTestId("agent-trace")).toHaveCount(0);
      const turn = page.getByTestId("turn").first();
      await expect(turn.getByRole("alert")).toContainText(t.errors.aborted);
      await expect(page.locator("#interview-field")).toBeFocused();
      await tap(turn.getByRole("button", { name: t.agent.retry }));
      await expect(turn.getByRole("alert")).toContainText(t.errors.provider_unavailable);
      await expect(page.getByTestId("turn")).toHaveCount(1);
    });
  });
}
