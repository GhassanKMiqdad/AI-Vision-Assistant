# Information Architecture

> Status: **Draft v1.0**. This defines the target structure for the web (Next.js App Router) and mobile (Flutter) clients. Object model per [`../architecture/API_SPECIFICATION.md`](../architecture/API_SPECIFICATION.md) §3.

## 1. Object model

```
User
 └── Session (1..n)                       one image or document + everything derived from it
      ├── ImageAsset (1)                  preview (≤2048 px, metadata stripped) + original
      │     └── pages (PDF: page_count, first ≤10 processed)
      ├── Analysis (0..n, oldest → newest)  kind: describe | ocr | document
      │     ├── provider: ProviderRef      provider · model · mode (live | basic | demo)
      │     └── result: AnalysisResult
      │           ├── summary             → Plate "reading"
      │           ├── objects[]           → Annotations (+ Regions when box ≠ null)
      │           ├── text_blocks[]       → Text annotations (+ Text regions)
      │           ├── document            → Fields
      │           ├── measurements        → MetaStrip + Measurements section
      │           ├── quality, warnings   → Notices
      │           └── tags[]              → Plate tags
      └── Message (0..n, oldest → newest)  role: user | assistant; assistant carries ProviderRef
```

### UI vocabulary mapping

The interface uses editorial names. Code and API use contract names. Keep both columns consistent across docs and strings.

| Contract | UI term (EN) | UI term (AR) | Notes |
|---|---|---|---|
| Session | Session | جلسة | One item in History |
| ImageAsset | Image / Document | صورة / مستند | "Document" when `source_kind = pdf` or the latest analysis is `document` |
| Analysis | Plate | لوحة | Numbered `PL. 001` / «لوحة 001» within a session |
| `summary` | Reading | القراءة | The paragraph under the plate title |
| DetectedObject / TextBlock | Finding / Line | ملاحظة / سطر | Numbered ①②③ |
| `box` | Region | منطقة | Drawn only if returned |
| Message (user) | Question | سؤال | `Q1` / «س1» |
| Message (assistant) | Answer | إجابة | Carries provenance |
| ProviderRef | Provenance | المصدر | Stamp |
| `mode: basic` | Basic | أساسي | "No vision model" |
| `mode: demo` | Demo | تجريبي | "Illustrative data" |
| Session list | History | السجل | |
| `kind: describe` | Describe | صِف | Action verb |
| `kind: ocr` | Read text | اقرأ النص | |
| `kind: document` | Read document | حلّل المستند | |

## 2. Web sitemap

All user-facing routes are prefixed with the locale segment `[locale]` ∈ {`ar`, `en`}.

```
/                                → 307 to /ar (or /en from stored preference; see §5)
/[locale]                        Workspace: empty Stage (iris) + upload entry; signed-out landing state
/[locale]/s/[id]                 Session: Stage + Reading (plates, interview thread)
/[locale]/history                History index (search, filters, pinned section)
/[locale]/settings               Settings: Profile · Language · Appearance · Accessibility · Privacy · Account
/[locale]/sign-in                Sign in (supports ?next=)
/[locale]/sign-up                Create account (supports ?next=)
/[locale]/not-found              404 (also rendered for sessions not owned by the user; API returns 404)
```

| Route | Auth | Title pattern (EN / AR) | Primary hero moment |
|---|---|---|---|
| `/[locale]` | Optional (upload needs auth) | "Look · AI Vision Assistant" / «انظر · مساعد الرؤية» | Iris on the empty Stage |
| `/[locale]/s/[id]` | Required | "{session title} · AI Vision Assistant" | The latest Plate |
| `/[locale]/history` | Required | "History" / «السجل» | The index |
| `/[locale]/settings` | Required | "Settings" / «الإعدادات» | None (utility screen) |
| `/[locale]/sign-in` | Guest only | "Sign in" / «تسجيل الدخول» | Small iris mark + form |
| `/[locale]/sign-up` | Guest only | "Create account" / «إنشاء حساب» | Same |

**Query parameters (web):**

| Route | Param | Purpose |
|---|---|---|
| `/sign-in`, `/sign-up` | `next` | Same-origin relative path to return to; validated against an allowlist of route patterns (open-redirect prevention) |
| `/history` | `q`, `pinned`, `tag` | Mirror API filters so the view is shareable with oneself and survives reload |
| `/s/[id]` | `plate` | Optional plate number to expand and scroll to, e.g. `?plate=2` |

**Settings sections** are anchors on one page (`#profile`, `#language`, `#appearance`, `#accessibility`, `#privacy`, `#account`), not separate routes, so the page stays short and scannable.

## 3. Mobile screen map

```
Launch
 ├── First run: Language choice (العربية / English) → Sign in / Create account
 └── Signed in → Shell
      ├── Look (tab 1)          iris capture button · choose from photos · recent 3 sessions
      │    ├── Camera           full-screen capture with viewfinder brackets
      │    │    └── Confirm     Use photo / Retake
      │    └── Session          Stage pinned top · Reading scrolls below · composer at bottom
      │         ├── Plate detail (expanded plate; Exploded View)
      │         ├── Region focus (zoomed Stage on a region)
      │         └── Session menu: Rename · Pin · Tags · Export · Delete
      ├── History (tab 2)       search · filter chips · pinned · index
      │    └── Session (same as above)
      └── Settings (tab 3)      Profile · Language · Appearance · Accessibility · Privacy · Account
```

- **Navigation:** a bottom navigation bar with three destinations (Look «انظر», History «السجل», Settings «الإعدادات»). In RTL the order mirrors, so Look sits at the inline-start (right) side.
- **Deep links:** `ava://s/{id}` and universal/app links `https://{host}/{locale}/s/{id}` open the Session screen if signed in; otherwise sign-in first, then the session. Hostname is a deployment decision.
- **Share-into-app (Should):** the incoming image opens the Session flow directly after upload.

## 4. Navigation model

### Web global header (all authenticated routes)

```
[inline-start]  Iris mark (→ /[locale])   Look   History                   [inline-end]  Language  Theme  Account menu
```

- The Iris mark is also the home link. It reflects the global iris state at header size (Motion "Recede").
- "Look" opens `/[locale]`, the new-session entry point.
- The account menu holds Settings and Sign out.
- On compact widths, Look, History and Settings collapse into a menu button; Language stays visible.
- Skip link "Skip to content" / «انتقل إلى المحتوى» is the first focusable element.

### Session screen local navigation

- Plates are ordered oldest to newest; the newest is expanded. A plate index in the margin column (`PL. 001 · PL. 002 …`) jumps between plates.
- The interview thread follows the plates within the Reading column.
- Keyboard: see [`../design/INTERACTION_GUIDELINES.md`](../design/INTERACTION_GUIDELINES.md) §6.

### Back behaviour

| From | Back goes to |
|---|---|
| Session opened from History | History, with scroll position and filters restored |
| Session created from Look | Look (empty Stage), not the upload step |
| Sign-in reached from a protected route | The route that redirected (`next`) after success |
| Camera (mobile) | Look; any unconfirmed capture is discarded after confirmation |

## 5. Locale and URL rules

- The locale lives in the URL (`/ar/…`, `/en/…`) so it is linkable, crawlable for public pages and explicit for screen readers (`<html lang dir>`).
- Root `/` resolution order: a stored preference (cookie `ava_locale`), then `ar`. `Accept-Language` is **not** used to override the Arabic default (product decision: Arabic-first). It may be used only to show a one-time "Switch to English?" suggestion.
- Changing the language while signed in also sends `PATCH /me { locale }`.
- The analysis/answer language is independent of the URL locale (FR-00.8).

## 6. Search and findability

- History search `q` targets: title, tags, latest summary, extracted text. The match source appears in the row ("Matched in text" / «تطابق في النص»).
- Arabic search normalisation (target, server-side): ignore tashkeel (diacritics) and tatweel; normalise alef variants (أ إ آ → ا), taa marbuta/haa (ة/ه) and alef maqsura/yaa (ى/ي) for matching only; stored text is never modified.
- Empty search result: "No sessions match '{q}'." / «لا توجد جلسات تطابق "{q}".» with a "Clear search" action.

## 7. Content hierarchy per primary screen

| Screen | Level 1 (h1) | Level 2 | Level 3 |
|---|---|---|---|
| Workspace (empty) | Tagline (visually) / "Look at an image" (accessible h1) | – | – |
| Session | Session title | Plates (each an `h2`: "PL. 002 · Extracted text"); "Questions" | Plate sections: Reading, Findings, Measurements, Notices |
| History | "History" | "Pinned", "All sessions" | – |
| Settings | "Settings" | One per section | Field groups |

## 8. Assumptions

- A1. The workspace at `/[locale]` doubles as the signed-out landing page. A separate marketing site is out of scope.
- A2. `not-found` is rendered rather than navigated to, so the URL is preserved.
- A3. Arabic search normalisation needs backend support (e.g. a normalised search column). The API contract does not specify it, so it is a target.
- A4. The mobile app uses three tabs, not five. Exploded View and region focus are sub-views of the Session, not destinations.
