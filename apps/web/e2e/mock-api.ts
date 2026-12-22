import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import type { Page, Route } from "@playwright/test";
import type {
  AgentRun,
  AgentRunDetail,
  AgentStep,
  Analysis,
  AnalysisKind,
  Capabilities,
  Language,
  Message,
  Mode,
  SessionDetail,
  SessionSummary,
  User,
} from "../src/lib/api/types";

/**
 * In-browser fake of the v1 API (docs/architecture/API_SPECIFICATION.md), so the
 * e2e suite runs without the FastAPI service. It also enforces the client
 * contract: X-AVA-Client on every request and X-AVA-CSRF on unsafe methods.
 */
export const FIXTURE_JPEG = readFileSync(resolve(__dirname, "fixtures/storefront.jpg"));
export const FIXTURE_PATH = resolve(__dirname, "fixtures/storefront.jpg");

export interface MockOptions {
  authed?: boolean;
  visionMode?: Mode | "unavailable";
  /** Pre-existing archive entries. */
  seed?: number;
  /** Make POST /sessions/{id}/messages fail once with 502. */
  failNextMessage?: boolean;
  /** capabilities.vision.verified when the vision mode is live (default true). */
  visionVerified?: boolean | null;
  /** capabilities.account.email_delivery (default "outbox", as on a dev server). */
  emailDelivery?: "disabled" | "outbox" | "smtp";
  /** The signed-in user's e-mail is already verified. */
  emailVerified?: boolean;
  /** POST /auth/logout fails (500) or the connection drops; the server session stays valid. */
  failLogout?: "server" | "network";
  /** Hold POST /sessions for this long (ms), to observe upload progress / cancel. */
  uploadDelayMs?: number;
  /** Seed one PDF session with this many pages (first in the list). */
  seedPdf?: number;
  /** Long titles/snippets for layout stress tests. */
  longContent?: boolean;
  /** capabilities.agent.mode — "unavailable" by default, as in a fresh dev setup. */
  agentMode?: "live" | "unavailable";
  /** Agent runs to script, consumed in order; then "tools". */
  agentScenarios?: AgentScenario[];
  /**
   * Deliver the agent's SSE frames one by one (in-page fetch shim) instead of all at once,
   * holding the terminal frame until `window.__releaseAgent()`; for the live-trace tests.
   */
  paceAgent?: { delayMs?: number; holdTerminal?: boolean };
}

export type AgentScenario = "tools" | "tool_error" | "model_error";

export interface MockState {
  authed: boolean;
  user: User;
  sessions: SessionDetail[];
  calls: { method: string; path: string }[];
  violations: string[];
  failNextMessage: boolean;
  agentRequests: { task: string; language?: string | null; allow_write?: boolean }[];
  messageRequests: { content: string; language?: string | null }[];
  runs: AgentRunDetail[];
}

let seq = 0;
const uuid = () => {
  seq += 1;
  const hex = (seq * 2654435761).toString(16).padStart(8, "0").slice(-8);
  return `${hex}-4a1b-4c2d-8e3f-${String(seq).padStart(12, "0")}`;
};
const now = () => new Date(Date.UTC(2026, 10, 28, 9, 30 + seq)).toISOString();

const W = 1600;
const H = 1200;

function measurements() {
  return {
    width: W,
    height: H,
    aspect_ratio: W / H,
    mean_brightness: 0.34,
    contrast: 0.41,
    sharpness: 0.72,
    dominant_colors: [
      { hex: "#2b3631", ratio: 0.46 },
      { hex: "#d79a55", ratio: 0.17 },
      { hex: "#121714", ratio: 0.12 },
      { hex: "#7f9566", ratio: 0.07 },
      { hex: "#d9d4c7", ratio: 0.05 },
    ],
    orientation: "landscape" as const,
  };
}

const COPY = {
  en: {
    summary:
      "A narrow café storefront at dusk. A lit window with two pendant lamps sits to the left of a dark green door; a bicycle leans against the wall and an olive tree stands in a terracotta pot.",
    objects: ["Shop sign “CAFÉ LUMEN”", "Bicycle", "Olive tree in a pot", "Window with pendant lamps", "Door with an OPEN sign", "Cups on a shelf"],
    warning: "Object positions are approximate.",
    answer: "The sign above the window reads “CAFÉ LUMEN”, with “مقهى لومن” beneath it in Arabic. The door sign says OPEN.",
    basicSummary: "Landscape image, 1600×1200. Mostly dark green and amber tones; medium-low brightness, moderate contrast. Text was detected in 4 lines.",
    basicAnswer: "No vision model is configured, so I can’t look at the image. From the extracted text: “CAFÉ LUMEN”, “مقهى لومن”, “OPEN”, “مفتوح”.",
    title: "Café storefront",
  },
  ar: {
    summary:
      "واجهة مقهى ضيّقة عند الغروب. نافذة مضاءة بمصباحين معلّقين إلى يسار باب أخضر داكن، ودرّاجة مسنودة إلى الجدار، وشجرة زيتون في أصيص فخاري.",
    objects: ["لافتة المحل «CAFÉ LUMEN»", "درّاجة هوائية", "شجرة زيتون في أصيص", "نافذة بمصابيح معلّقة", "باب عليه لافتة «مفتوح»", "أكواب على رفّ"],
    warning: "مواضع العناصر تقريبية.",
    answer: "تقول اللافتة فوق النافذة «CAFÉ LUMEN» وتحتها بالعربية «مقهى لومن»، أما لافتة الباب فتقول «مفتوح».",
    basicSummary: "صورة أفقية بأبعاد 1600×1200. تغلب عليها درجات الأخضر الداكن والكهرماني، وسطوعها متوسط إلى منخفض وتباينها معتدل. رُصد نص في 4 أسطر.",
    basicAnswer: "لم يُضبط نموذج رؤية، لذا لا يمكنني النظر إلى الصورة. من النص المستخرج: «CAFÉ LUMEN» و«مقهى لومن» و«OPEN» و«مفتوح».",
    title: "واجهة مقهى",
  },
};

const BOXES = [
  { x: 0.2375, y: 0.125, w: 0.525, h: 0.125 },
  { x: 0.09, y: 0.67, w: 0.322, h: 0.233 },
  { x: 0.7675, y: 0.498, w: 0.1525, h: 0.385 },
  { x: 0.12, y: 0.31, w: 0.36, h: 0.447 },
  { x: 0.52, y: 0.31, w: 0.196, h: 0.577 },
  null,
];

const TEXT = [
  { text: "CAFÉ LUMEN", box: { x: 0.3156, y: 0.1417, w: 0.369, h: 0.0583 }, language: "en" as const, confidence: 0.97 },
  { text: "مقهى لومن", box: { x: 0.45, y: 0.21, w: 0.1, h: 0.036 }, language: "ar" as const, confidence: 0.88 },
  { text: "OPEN", box: { x: 0.5875, y: 0.439, w: 0.0625, h: 0.025 }, language: "en" as const, confidence: 0.95 },
  { text: "مفتوح", box: { x: 0.6, y: 0.468, w: 0.0375, h: 0.022 }, language: "ar" as const, confidence: 0.81 },
];

function makeAnalysis(sessionId: string, kind: AnalysisKind, lang: Language, mode: Mode): Analysis {
  const c = COPY[lang];
  const live = mode !== "basic";
  const text_blocks = TEXT.map((t, i) => ({ ...t, line_index: i, page: 1 }));
  const provider =
    kind === "ocr"
      ? { provider: "tesseract", model: "tesseract 5.3 ara+eng", mode: "live" as Mode }
      : live
        ? { provider: "ollama", model: "qwen2.5vl:7b", mode }
        : { provider: "basic", model: null, mode: "basic" as Mode };
  return {
    id: uuid(),
    session_id: sessionId,
    kind,
    status: "completed",
    language: lang,
    provider,
    result: {
      summary: kind === "ocr" ? null : live ? c.summary : c.basicSummary,
      objects:
        kind === "describe" && live
          ? c.objects.map((label, i) => ({ label, confidence: [0.94, 0.91, 0.86, 0.83, 0.79, null][i], box: BOXES[i], source: "vlm" as const }))
          : [],
      text_blocks: kind === "describe" && live ? [] : text_blocks,
      full_text: TEXT.map((t) => t.text).join("\n"),
      document:
        kind === "document"
          ? {
              doc_type: "unknown",
              pages: 1,
              fields: [
                { key: lang === "ar" ? "اسم المحل" : "Business name", value: "CAFÉ LUMEN", kind: "text", confidence: 0.92 },
                { key: lang === "ar" ? "الحالة" : "Status", value: "OPEN", kind: "text", confidence: 0.9 },
              ],
            }
          : null,
      tags: lang === "ar" ? ["مقهى", "واجهة", "مساء"] : ["café", "storefront", "dusk"],
      measurements: measurements(),
      quality: { ocr_mean_confidence: kind === "describe" && live ? null : 0.9, low_light: true, blurry: false, low_resolution: false, notes: [] },
      warnings: live && kind === "describe" ? [c.warning] : [],
      visual_pages: kind === "ocr" || !live ? [] : [1],
      text_pages: kind === "describe" && live ? [] : [1],
    },
    error: null,
    created_at: now(),
    completed_at: now(),
    duration_ms: kind === "ocr" ? 640 : 2380,
  };
}

function summary(s: SessionDetail): SessionSummary {
  const { image: _i, analyses: _a, messages: _m, ...rest } = s;
  void _i;
  void _a;
  void _m;
  return rest;
}

function newSession(title: string, lang: Language, extra: Partial<SessionDetail> = {}): SessionDetail {
  const id = uuid();
  return {
    id,
    title,
    pinned: false,
    tags: [],
    source_kind: "image",
    preview_url: `/api/v1/sessions/${id}/image`,
    snippet: null,
    analysis_count: 0,
    message_count: 0,
    created_at: now(),
    updated_at: now(),
    image: {
      mime_type: "image/jpeg",
      original_mime_type: "image/jpeg",
      width: W,
      height: H,
      size_bytes: FIXTURE_JPEG.length,
      page_count: null,
      sha256: "0".repeat(64),
      exif_stripped: true,
    },
    analyses: [],
    messages: [],
    ...extra,
  };
}

const SEED_TITLES = {
  en: ["Receipt, Thursday lunch", "Street sign near the station", "Lecture whiteboard", "Medicine label", "Menu at the corner bakery", "Train timetable"],
  ar: ["إيصال غداء الخميس", "لافتة قرب المحطة", "سبّورة المحاضرة", "ملصق الدواء", "قائمة المخبز", "جدول القطارات"],
};

const LONG = {
  en: {
    title: "Minutes of the quarterly residents’ association meeting, including the revised maintenance schedule and the full budget appendix",
    snippet:
      "Item 4 — The committee approved the revised schedule for lift maintenance, façade cleaning and the replacement of the entrance intercom, subject to the contractor confirming the dates in writing before the end of the month.",
  },
  ar: {
    title: "محضر الاجتماع الفصلي لجمعية السكان، بما في ذلك جدول الصيانة المعدّل وملحق الميزانية الكامل",
    snippet:
      "البند الرابع — وافقت اللجنة على الجدول المعدّل لصيانة المصاعد وتنظيف الواجهة واستبدال جهاز الاتصال الداخلي عند المدخل، على أن يؤكد المقاول المواعيد كتابيًا قبل نهاية الشهر.",
  },
};

const visionModeOf = (opts: MockOptions): Mode => (opts.visionMode === "live" || opts.visionMode === undefined ? "live" : opts.visionMode === "demo" ? "demo" : "basic");

const PDF_COPY = {
  en: {
    title: "Electricity bill, March",
    lines: [
      ["NORTHGRID ENERGY", "Invoice no. 2026-0315", "Billing period: 1–31 March 2026"],
      ["Consumption: 412 kWh", "Rate: 0.21 per kWh", "Subtotal: 86.52"],
      ["VAT 15%: 12.98", "Total due: 99.50", "Due date: 15 April 2026"],
    ],
    summary: "A three-page electricity invoice. The first page shows the supplier, invoice number and billing period.",
  },
  ar: {
    title: "فاتورة الكهرباء، مارس",
    lines: [
      ["شركة الشبكة الشمالية للطاقة", "رقم الفاتورة 2026-0315", "فترة الفوترة: 1–31 مارس 2026"],
      ["الاستهلاك: 412 كيلوواط ساعة", "السعر: 0.21 لكل كيلوواط ساعة", "المجموع الفرعي: 86.52"],
      ["ضريبة القيمة المضافة 15%: 12.98", "المبلغ المستحق: 99.50", "تاريخ الاستحقاق: 15 أبريل 2026"],
    ],
    summary: "فاتورة كهرباء من ثلاث صفحات. تعرض الصفحة الأولى اسم المورد ورقم الفاتورة وفترة الفوترة.",
  },
};

/** A document page as SVG (800×1100): three text lines at known boxes. */
function pageSvg(lang: Language, n: number): string {
  const lines = PDF_COPY[lang].lines[(n - 1) % 3];
  const rtl = lang === "ar";
  const rows = lines
    .map(
      (l, i) =>
        `<text x="${rtl ? 720 : 80}" y="${200 + i * 120}" font-size="34" font-family="Noto Naskh Arabic, IBM Plex Sans, sans-serif" text-anchor="${rtl ? "end" : "start"}" fill="#1a1a1a">${l}</text>`,
    )
    .join("");
  return `<svg xmlns="http://www.w3.org/2000/svg" width="800" height="1100" viewBox="0 0 800 1100"><rect width="800" height="1100" fill="#fbfaf7"/><rect x="40" y="40" width="720" height="1020" fill="none" stroke="#d8d3c8" stroke-width="2"/>${rows}<rect x="80" y="620" width="640" height="2" fill="#d8d3c8"/><rect x="80" y="680" width="420" height="18" fill="#e9e5dc"/><rect x="80" y="720" width="520" height="18" fill="#e9e5dc"/><rect x="80" y="760" width="360" height="18" fill="#e9e5dc"/><text x="400" y="1030" font-size="22" font-family="IBM Plex Mono, monospace" text-anchor="middle" fill="#8f887b">${n}</text></svg>`;
}

function newPdfSession(lang: Language, pages: number, mode: Mode): SessionDetail {
  const s = newSession(PDF_COPY[lang].title, lang, {
    source_kind: "pdf",
    snippet: PDF_COPY[lang].lines[0][0],
    analysis_count: 1,
  });
  s.image = { ...s.image, mime_type: "image/jpeg", original_mime_type: "application/pdf", width: 800, height: 1100, page_count: pages };
  s.analyses.push(makePdfAnalysis(s.id, "document", lang, mode, pages));
  return s;
}

function makePdfAnalysis(sessionId: string, kind: AnalysisKind, lang: Language, mode: Mode, pages: number): Analysis {
  const c = PDF_COPY[lang];
  const rtl = lang === "ar";
  const text_blocks = Array.from({ length: pages }, (_, p) =>
    c.lines[p % 3].map((text, i) => ({
      text,
      page: p + 1,
      line_index: p * 3 + i,
      language: lang as Language,
      confidence: [0.96, 0.91, p === 2 && i === 2 ? 0.54 : 0.88][i],
      box: { x: rtl ? 0.35 : 0.1, y: (200 + i * 120 - 34) / 1100, w: 0.55, h: 44 / 1100 },
    })),
  ).flat();
  const live = mode !== "basic";
  return {
    id: uuid(),
    session_id: sessionId,
    kind,
    status: "completed",
    language: lang,
    provider: kind === "ocr" ? { provider: "tesseract", model: "tesseract 5.3 ara+eng", mode: "live" } : live ? { provider: "ollama", model: "qwen2.5vl:7b", mode } : { provider: "basic", model: null, mode: "basic" },
    result: {
      summary: kind === "ocr" ? null : live ? c.summary : null,
      objects: [],
      text_blocks,
      full_text: text_blocks.map((b) => b.text).join("\n"),
      document:
        kind === "document"
          ? {
              doc_type: "invoice",
              pages,
              fields: [
                { key: lang === "ar" ? "رقم الفاتورة" : "Invoice number", value: "2026-0315", kind: "number", confidence: 0.95 },
                { key: lang === "ar" ? "المبلغ المستحق" : "Total due", value: "99.50", kind: "amount", confidence: 0.9 },
                { key: lang === "ar" ? "تاريخ الاستحقاق" : "Due date", value: "2026-04-15", kind: "date", confidence: 0.58 },
              ],
            }
          : null,
      tags: [],
      measurements: { ...measurements(), width: 800, height: 1100, aspect_ratio: 800 / 1100, orientation: "portrait", dominant_colors: [{ hex: "#fbfaf7", ratio: 0.9 }] },
      quality: { ocr_mean_confidence: 0.87, low_light: false, blurry: false, low_resolution: false, notes: [] },
      warnings: [],
      visual_pages: live && kind !== "ocr" ? [1] : [],
      text_pages: Array.from({ length: pages }, (_, i) => i + 1),
    },
    error: null,
    created_at: now(),
    completed_at: now(),
    duration_ms: 3120,
  };
}

export async function mockApi(page: Page, lang: Language, opts: MockOptions = {}): Promise<MockState> {
  // Ids and timestamps restart per page, so screenshots don't depend on test order.
  seq = 0;
  const visionMode = opts.visionMode ?? "live";
  const state: MockState = {
    authed: opts.authed ?? false,
    user: {
      id: uuid(),
      email: "rana@example.com",
      display_name: lang === "ar" ? "رنا" : "Rana",
      locale: lang,
      created_at: "2026-09-14T08:00:00Z",
      email_verified_at: opts.emailVerified ? "2026-09-14T08:05:00Z" : null,
    },
    sessions: [],
    calls: [],
    violations: [],
    failNextMessage: opts.failNextMessage ?? false,
    agentRequests: [],
    messageRequests: [],
    runs: [],
  };
  const scenarios = [...(opts.agentScenarios ?? [])];
  const agentMode = opts.agentMode ?? "unavailable";
  if (opts.paceAgent) await paceAgentStream(page, opts.paceAgent);
  for (let i = 0; i < (opts.seed ?? 0); i++) {
    const s = newSession(opts.longContent && i === 1 ? LONG[lang].title : SEED_TITLES[lang][i % 6], lang, {
      tags: i % 2 ? [lang === "ar" ? "مستندات" : "documents"] : [lang === "ar" ? "شارع" : "street"],
      pinned: i === 0,
      snippet: opts.longContent && i === 1 ? LONG[lang].snippet : lang === "ar" ? "نص مستخرج من الصورة، السطر الأول." : "Extracted text, first line of the reading.",
      analysis_count: 1 + (i % 3),
      message_count: 2 * (i % 2),
    });
    state.sessions.unshift(s);
  }
  if (opts.seedPdf) state.sessions.unshift(newPdfSession(lang, opts.seedPdf, visionModeOf(opts)));

  const caps: Capabilities = {
    vision: {
      provider: visionMode === "live" ? "ollama" : visionMode === "unavailable" ? "none" : "basic",
      model: visionMode === "live" ? "qwen2.5vl:7b" : null,
      mode: visionMode,
      languages: ["ar", "en"],
      note: visionMode === "live" && opts.visionVerified === false ? "Connection refused: http://localhost:11434" : null,
      verified: visionMode === "live" ? (opts.visionVerified === undefined ? true : opts.visionVerified) : null,
      checked_at: visionMode === "live" && opts.visionVerified !== null ? "2026-11-28T09:29:00Z" : null,
    },
    ocr: { provider: "tesseract", model: "tesseract 5.3 ara+eng", mode: "live", languages: ["ar", "en"], note: null, verified: true, checked_at: "2026-11-28T09:29:00Z" },
    detection: { provider: "none", model: null, mode: "unavailable", languages: [], note: null, verified: null, checked_at: null },
    agent:
      agentMode === "live"
        ? { provider: "ollama", model: AGENT_MODEL, mode: "live", languages: ["ar", "en"], note: null, verified: true, checked_at: "2026-11-28T09:29:00Z" }
        : { provider: "none", model: null, mode: "unavailable", languages: [], note: "No agent model is configured.", verified: null, checked_at: null },
    limits: { max_upload_bytes: 15 * 1024 * 1024, accepted_mime_types: ["image/jpeg", "image/png", "image/webp", "application/pdf"], max_pdf_pages: 10, max_question_chars: 2000 },
    account: { email_delivery: opts.emailDelivery ?? "outbox" },
  };

  const json = (route: Route, status: number, body: unknown) =>
    route.fulfill({ status, contentType: "application/json", headers: { "X-Request-ID": "req-test" }, body: JSON.stringify(body) });
  const err = (route: Route, status: number, code: string, message = code) =>
    json(route, status, { error: { code, message, details: null, request_id: "req-test" } });

  await page.route("**/api/v1/**", async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const path = url.pathname.replace(/^\/api\/v1/, "");
    const method = req.method();
    const headers = req.headers();
    state.calls.push({ method, path });
    // <img> requests cannot carry custom headers; every fetch() must.
    const isImage = /\/image$/.test(path);
    if (!isImage && headers["x-ava-client"] !== "web") state.violations.push(`missing X-AVA-Client on ${method} ${path}`);
    if (!["GET", "HEAD"].includes(method) && headers["x-ava-csrf"] !== "1") {
      state.violations.push(`missing CSRF on ${method} ${path}`);
      return err(route, 403, "forbidden");
    }

    if (path === "/capabilities") return json(route, 200, caps);
    if (path === "/health") return json(route, 200, { status: "ok", version: "test", database: "ok" });

    if (path === "/auth/login" || path === "/auth/register") {
      const body = req.postDataJSON() as { email: string; password: string; display_name?: string };
      if (path === "/auth/login" && body.password !== "correct horse battery") return err(route, 401, "unauthorized");
      state.authed = true;
      state.user = { ...state.user, email: body.email, display_name: body.display_name ?? state.user.display_name };
      return json(route, path === "/auth/login" ? 200 : 201, {
        user: state.user,
        access_token: "x",
        refresh_token: null,
        token_type: "bearer",
        expires_in: 900,
      });
    }
    if (path === "/auth/refresh") return state.authed ? json(route, 200, { user: state.user, access_token: "x", refresh_token: null, token_type: "bearer", expires_in: 900 }) : err(route, 401, "unauthorized");
    if (path === "/auth/logout") {
      if (opts.failLogout === "network") return route.abort("connectionreset");
      if (opts.failLogout === "server") return err(route, 500, "internal_error");
      state.authed = false;
      return route.fulfill({ status: 204 });
    }
    const delivery = caps.account.email_delivery;
    if (path === "/auth/password-reset/request") {
      if (delivery === "disabled") return err(route, 503, "provider_unavailable");
      return json(route, 202, { status: "accepted", delivery });
    }
    if (path === "/auth/password-reset/confirm") {
      const body = req.postDataJSON() as { token: string };
      return body.token === "good-token" ? route.fulfill({ status: 204 }) : err(route, 400, "bad_request", "Invalid or expired token");
    }
    if (path === "/auth/email/verify/confirm") {
      const body = req.postDataJSON() as { token: string };
      if (body.token !== "good-token") return err(route, 400, "bad_request", "Invalid or expired token");
      state.user = { ...state.user, email_verified_at: "2026-11-28T10:00:00Z" };
      return route.fulfill({ status: 204 });
    }

    if (!state.authed) return err(route, 401, "unauthorized");

    if (path === "/auth/email/verify/request") {
      if (delivery === "disabled") return err(route, 503, "provider_unavailable");
      return json(route, 202, { status: "accepted", delivery });
    }

    if (path === "/me") {
      if (method === "GET") return json(route, 200, state.user);
      if (method === "PATCH") {
        state.user = { ...state.user, ...(req.postDataJSON() as object) };
        return json(route, 200, state.user);
      }
      if (method === "DELETE") {
        state.authed = false;
        state.sessions = [];
        return route.fulfill({ status: 204 });
      }
    }

    if (path === "/sessions" && method === "GET") {
      const q = url.searchParams.get("q")?.toLowerCase();
      const pinned = url.searchParams.get("pinned");
      const tag = url.searchParams.get("tag");
      const limit = Number(url.searchParams.get("limit") ?? 20);
      const cursor = Number(url.searchParams.get("cursor") ?? 0);
      let items = state.sessions.map(summary);
      if (q) items = items.filter((s) => s.title.toLowerCase().includes(q) || s.snippet?.toLowerCase().includes(q));
      if (pinned === "true") items = items.filter((s) => s.pinned);
      if (tag) items = items.filter((s) => s.tags.includes(tag));
      const page = items.slice(cursor, cursor + limit);
      return json(route, 200, { items: page, next_cursor: cursor + limit < items.length ? String(cursor + limit) : null });
    }
    if (path === "/sessions" && method === "POST") {
      if (opts.uploadDelayMs) await new Promise((r) => setTimeout(r, opts.uploadDelayMs));
      const isPdf = /filename="[^"]*\.pdf"/i.test(req.postDataBuffer()?.toString("latin1") ?? "");
      const s = isPdf ? newPdfSession(lang, 3, visionModeOf(opts)) : newSession(COPY[lang].title, lang);
      state.sessions.unshift(s);
      return json(route, 201, s);
    }

    const ag = /^\/sessions\/([^/]+)\/agent\/runs(?:\/([^/]+))?$/.exec(path);
    if (ag) {
      const s = state.sessions.find((x) => x.id === ag[1]);
      if (!s) return err(route, 404, "not_found");
      if (method === "GET" && ag[2]) {
        const run = state.runs.find((r) => r.id === ag[2] && r.session_id === s.id);
        return run ? json(route, 200, run) : err(route, 404, "not_found", "Agent run not found");
      }
      if (method === "GET") {
        const list = state.runs.filter((r) => r.session_id === s.id).map(({ steps: _s, ...r }) => (void _s, r));
        return json(route, 200, list.reverse().slice(0, 20));
      }
      if (method === "POST") {
        const body = req.postDataJSON() as MockState["agentRequests"][number];
        state.agentRequests.push(body);
        if (agentMode === "unavailable") {
          return err(route, 503, "provider_unavailable", "No agent model is configured. Start a local model (Ollama) and set AVA_AGENT_PROVIDER=ollama.");
        }
        const scenario = scenarios.shift() ?? "tools";
        const frames = runAgentScenario(state, s, lang, body, scenario);
        return route.fulfill({
          status: 200,
          contentType: "text/event-stream",
          headers: { "Cache-Control": "no-cache", "X-Request-ID": "req-test" },
          body: frames.join(""),
        });
      }
    }

    const pg = /^\/sessions\/([^/]+)\/pages\/(\d+)\/image$/.exec(path);
    if (pg) {
      const s = state.sessions.find((x) => x.id === pg[1]);
      const n = Number(pg[2]);
      if (!s || !s.image.page_count || n < 1 || n > s.image.page_count) return err(route, 404, "not_found");
      return route.fulfill({ status: 200, contentType: "image/svg+xml", body: pageSvg(lang, n) });
    }

    const m = /^\/sessions\/([^/]+)(\/[a-z]+)?$/.exec(path);
    if (m) {
      const s = state.sessions.find((x) => x.id === m[1]);
      if (!s) return err(route, 404, "not_found");
      const sub = m[2];
      if (!sub) {
        if (method === "GET") return json(route, 200, s);
        if (method === "PATCH") {
          Object.assign(s, req.postDataJSON(), { updated_at: now() });
          return json(route, 200, summary(s));
        }
        if (method === "DELETE") {
          state.sessions = state.sessions.filter((x) => x.id !== s.id);
          return route.fulfill({ status: 204 });
        }
      }
      if (sub === "/image") {
        if (s.source_kind === "pdf") return route.fulfill({ status: 200, contentType: "image/svg+xml", body: pageSvg(lang, 1) });
        return route.fulfill({ status: 200, contentType: "image/jpeg", body: FIXTURE_JPEG });
      }
      if (sub === "/analyses" && method === "POST") {
        const body = req.postDataJSON() as { kind: AnalysisKind; language?: Language };
        await new Promise((r) => setTimeout(r, 450));
        const mode = visionMode === "live" ? "live" : visionMode === "demo" ? "demo" : "basic";
        const a = s.source_kind === "pdf" ? makePdfAnalysis(s.id, body.kind, body.language ?? lang, mode, s.image.page_count ?? 1) : makeAnalysis(s.id, body.kind, body.language ?? lang, mode);
        s.analyses.push(a);
        s.analysis_count += 1;
        s.snippet = a.result?.summary?.split(".")[0] ?? a.result?.full_text?.split("\n")[0] ?? null;
        return json(route, 201, a);
      }
      if (sub === "/messages" && method === "POST") {
        const body = req.postDataJSON() as { content: string; language?: Language | null };
        state.messageRequests.push(body);
        await new Promise((r) => setTimeout(r, 350));
        if (state.failNextMessage) {
          state.failNextMessage = false;
          return err(route, 502, "provider_error");
        }
        const user: Message = { id: uuid(), session_id: s.id, role: "user", content: body.content, provider: null, status: "completed", error: null, created_at: now(), grounding_analysis_id: null };
        const live = visionMode === "live";
        const answerLang = (body.language ?? lang) as Language;
        const grounding = [...s.analyses].reverse().find((a) => a.status === "completed")?.id ?? null;
        const assistant: Message = {
          id: uuid(),
          session_id: s.id,
          role: "assistant",
          content: live ? COPY[answerLang].answer : COPY[answerLang].basicAnswer,
          provider: live ? { provider: "ollama", model: "qwen2.5vl:7b", mode: "live" } : { provider: "basic", model: null, mode: "basic" },
          status: "completed",
          error: null,
          created_at: now(),
          grounding_analysis_id: grounding,
        };
        s.messages.push(user, assistant);
        s.message_count += 2;
        return json(route, 201, { user_message: user, assistant_message: assistant });
      }
      if (sub === "/export") {
        return route.fulfill({
          status: 200,
          contentType: "text/plain",
          headers: { "Content-Disposition": `attachment; filename="session.${url.searchParams.get("format")}"` },
          body: "export",
        });
      }
    }
    return err(route, 404, "not_found");
  });
  return state;
}

// ------------------------------------------------------------------ agent (v1.1)

export const AGENT_MODEL = "qwen2.5:7b-instruct";

const AGENT_COPY = {
  en: {
    answer:
      "The sign reads “CAFÉ LUMEN”, with “مقهى لومن” beneath it, and the door sign says OPEN. The photo is fairly dark (mean brightness 0.34), but the sign stays legible when magnified.",
    failed: "The agent could not finish this request.",
    tags: ["café", "storefront", "open"],
  },
  ar: {
    answer:
      "تقول اللافتة «CAFÉ LUMEN» وتحتها «مقهى لومن»، وعلى الباب لافتة «مفتوح». الصورة داكنة نسبيًا (متوسط السطوع 0.34)، لكن اللافتة تبقى مقروءة عند تكبيرها.",
    failed: "تعذّر على الوكيل إكمال هذا الطلب.",
    tags: ["مقهى", "واجهة", "مفتوح"],
  },
};

const sse = (event: string, data: unknown) => `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;

type ToolStep =
  | { name: string; args: Record<string, unknown>; result: Record<string, unknown>; ms: number }
  | { name: string; args: Record<string, unknown>; error: { code: string; message: string }; ms: number };

/** Build the SSE frames of one scripted run and apply its effects to the mock state. */
function runAgentScenario(
  state: MockState,
  s: SessionDetail,
  lang: Language,
  body: MockState["agentRequests"][number],
  scenario: AgentScenario,
): string[] {
  const language = (body.language ?? lang) as Language;
  const c = AGENT_COPY[language];
  const created = now();
  const user: Message = { id: uuid(), session_id: s.id, role: "user", content: body.task, provider: null, status: "completed", error: null, created_at: created, grounding_analysis_id: null };
  const permissions = body.allow_write ? ["analyze", "read", "write"] : ["analyze", "read"];
  const run: AgentRun = {
    id: uuid(),
    session_id: s.id,
    task: body.task,
    language,
    status: "running",
    provider: "ollama",
    model: AGENT_MODEL,
    mode: "live",
    permissions,
    answer: null,
    error: null,
    step_count: 0,
    tool_call_count: 0,
    user_message_id: user.id,
    assistant_message_id: null,
    duration_ms: null,
    created_at: created,
    completed_at: null,
  };
  s.messages.push(user);
  s.message_count += 1;
  const frames: string[] = [sse("run_started", { run, user_message: user })];
  const steps: AgentStep[] = [];
  let seqN = 0;
  const log = (step: number, type: string, tool: string | null, data: Record<string, unknown>, ms: number | null) =>
    steps.push({ seq: ++seqN, step, type, tool, data, duration_ms: ms, created_at: now() });

  const ocrAnalysis = () => {
    if (!s.analyses.some((a) => a.kind === "ocr")) {
      const a = makeAnalysis(s.id, "ocr", language, "live");
      s.analyses.push(a);
      s.analysis_count += 1;
    }
  };

  const plan: ToolStep[][] =
    scenario === "tool_error"
      ? [
          [{ name: "zoom_and_read", args: { x: 0.31, y: 0.14, w: 0.004, h: 0.003 }, error: { code: "invalid_arguments", message: "The region is too small to read." }, ms: 12 }],
          [{ name: "read_text", args: {}, result: { analysis_id: "ocr", newly_run: true, line_count: 4, text: TEXT.map((x) => x.text).join("\n") }, ms: 640 }],
        ]
      : scenario === "model_error"
        ? [[{ name: "read_text", args: {}, result: { line_count: 4, text: TEXT.map((x) => x.text).join("\n") }, ms: 610 }]]
        : [
            [
              { name: "read_text", args: {}, result: { analysis_id: "ocr", newly_run: true, line_count: 4, mean_confidence: 0.9, text: TEXT.map((x) => x.text).join("\n") }, ms: 640 },
              { name: "measure_image", args: {}, result: { measurements: { width: 1600, height: 1200, mean_brightness: 0.34, contrast: 0.41 }, engine: "deterministic" }, ms: 48 },
            ],
            [
              { name: "zoom_and_read", args: { x: 0.24, y: 0.12, w: 0.52, h: 0.14 }, result: { region: { x: 0.24, y: 0.12, w: 0.52, h: 0.14 }, text: "CAFÉ LUMEN\nمقهى لومن", mean_confidence: 0.95, stored: false }, ms: 1180 },
              ...(body.allow_write
                ? [{ name: "set_tags", args: { tags: c.tags }, result: { session_id: s.id, tags: c.tags }, ms: 9 } as ToolStep]
                : []),
            ],
          ];

  let calls = 0;
  let step = 0;
  for (const group of plan) {
    step += 1;
    frames.push(sse("model_reply", { step, tool_calls: group.map((g) => g.name), content: "" }));
    log(step, "model_reply", null, { content: "", tool_calls: group.map((g) => g.name) }, 900);
    for (const g of group) {
      const id = `call_${++calls}`;
      frames.push(sse("tool_call", { step, id, name: g.name, arguments: g.args }));
      log(step, "tool_call", g.name, { id, name: g.name, arguments: g.args }, null);
      if ("error" in g) {
        const observation = JSON.stringify({ error: g.error.code, message: g.error.message });
        frames.push(sse("tool_error", { step, id, name: g.name, code: g.error.code, message: g.error.message, duration_ms: g.ms }));
        log(step, "tool_error", g.name, { id, name: g.name, code: g.error.code, message: g.error.message, observation }, g.ms);
      } else {
        if (g.name === "read_text") ocrAnalysis();
        if (g.name === "set_tags") s.tags = [...c.tags];
        const observation = JSON.stringify(g.result);
        frames.push(sse("tool_result", { step, id, name: g.name, preview: observation.slice(0, 400), duplicate: false, duration_ms: g.ms }));
        log(step, "tool_result", g.name, { id, name: g.name, duplicate: false, observation }, g.ms);
      }
    }
  }
  step += 1;
  run.tool_call_count = calls;
  run.step_count = step;
  run.completed_at = now();
  run.duration_ms = scenario === "tools" ? 3240 : 2310;

  let assistant: Message;
  if (scenario === "model_error") {
    const error = { code: "provider_timeout" as const, message: "The agent model did not answer in time." };
    assistant = {
      id: uuid(),
      session_id: s.id,
      role: "assistant",
      content: c.failed,
      provider: { provider: "agent", model: AGENT_MODEL, mode: "live" },
      status: "failed",
      error: { ...error, details: null, request_id: null },
      created_at: now(),
      grounding_analysis_id: null,
    };
    Object.assign(run, { status: "failed", error, assistant_message_id: assistant.id });
    log(step, "error", null, error, 30000);
    frames.push(sse("error", { run, assistant_message: assistant, ...error }));
  } else {
    assistant = {
      id: uuid(),
      session_id: s.id,
      role: "assistant",
      content: c.answer,
      provider: { provider: "agent", model: AGENT_MODEL, mode: "live" },
      status: "completed",
      error: null,
      created_at: now(),
      grounding_analysis_id: null,
    };
    Object.assign(run, { status: "completed", answer: c.answer, assistant_message_id: assistant.id });
    frames.push(sse("model_reply", { step, tool_calls: [], content: c.answer.slice(0, 500) }));
    log(step, "model_reply", null, { content: c.answer.slice(0, 500), tool_calls: [] }, 1200);
    log(step, "final", null, { answer: c.answer, status: "completed" }, null);
    frames.push(": keep-alive\n\n");
    frames.push(sse("final", { run, assistant_message: assistant }));
  }
  s.messages.push(assistant);
  s.message_count += 1;
  s.updated_at = now();
  state.runs.push({ ...run, steps });
  return frames;
}

/**
 * page.route can only fulfil a whole body, so the stream arrives at once. For tests that
 * need to see the run *in flight*, this shim re-delivers the routed SSE body frame by frame
 * through a ReadableStream, optionally holding the terminal frame until
 * `window.__releaseAgent()` is called.
 */
async function paceAgentStream(page: Page, opts: { delayMs?: number; holdTerminal?: boolean }) {
  await page.addInitScript(
    ({ delayMs, holdTerminal }) => {
      const original = window.fetch.bind(window);
      let release: () => void = () => {};
      const released = new Promise<void>((r) => (release = r));
      (window as unknown as { __releaseAgent: () => void }).__releaseAgent = () => release();
      window.fetch = async (input: RequestInfo | URL, init?: RequestInit) => {
        const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
        const res = await original(input, init);
        if (!/\/agent\/runs$/.test(url) || (init?.method ?? "GET") !== "POST" || !res.ok || !res.body) return res;
        const text = await res.text();
        const frames = text.split(/(?<=\n\n)/).filter(Boolean);
        const enc = new TextEncoder();
        const signal = init?.signal;
        const body = new ReadableStream<Uint8Array>({
          async start(ctrl) {
            const aborted = () => !!signal?.aborted;
            signal?.addEventListener("abort", () => {
              try {
                ctrl.error(new DOMException("Aborted", "AbortError"));
              } catch {
                /* already closed */
              }
            });
            for (const f of frames) {
              if (aborted()) return;
              if (holdTerminal && /^event: (final|error)\n/.test(f)) await released;
              else await new Promise((r) => setTimeout(r, delayMs));
              if (aborted()) return;
              ctrl.enqueue(enc.encode(f));
            }
            ctrl.close();
          },
        });
        return new Response(body, { status: res.status, headers: res.headers });
      };
    },
    { delayMs: opts.delayMs ?? 260, holdTerminal: opts.holdTerminal ?? false },
  );
}
