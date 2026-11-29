# Product Requirements Document (PRD)

> Status: **Draft v1.0** for the MVP. Requirement IDs are stable. Do not renumber; deprecate instead. Contract references point to [`../architecture/API_SPECIFICATION.md`](../architecture/API_SPECIFICATION.md) (v1) and `ai/ava_ai/contracts.py`. Everything here describes **target behaviour**; implementation status is tracked in [`../engineering/DEVELOPMENT_ROADMAP.md`](../engineering/DEVELOPMENT_ROADMAP.md).

Related: [Vision](./PRODUCT_VISION.md) · [Personas](./USER_PERSONAS.md) · [Journeys](./USER_JOURNEYS.md) · [MVP scope](./MVP_SCOPE.md) · [UX spec](./UX_SPECIFICATION.md) · [Acceptance criteria](../engineering/ACCEPTANCE_CRITERIA.md)

## 1. Conventions

- **ID format:** `FR-<module>.<n>` for functional requirements and `NFR-<area>-<n>` for non-functional ones. Module `00` is cross-cutting foundation and `06` is account and privacy.
- **Priority (MoSCoW):** **M** must ship in MVP · **S** should ship in MVP and may slip to Beta with founder approval · **C** could, if cheap · **W** won't in MVP (listed for traceability).
- **Platforms:** W = web (Next.js), A = Android, I = iOS (Flutter), B = backend.
- "The client" means both the web and mobile apps unless stated otherwise.

## 2. Functional requirements

### FR-00 Foundation (cross-cutting)

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-00.1 | The default UI language is Arabic (`ar`) with RTL layout. English (`en`, LTR) is selectable from every screen that has a header, including sign-in. The choice persists locally and, when signed in, to `User.locale`. | M | W A I | `PATCH /me` |
| FR-00.2 | On start, and on reconnect, the client fetches `GET /capabilities` and adapts: features whose provider `mode` is `unavailable` are disabled with the provider `note`; `basic` and `demo` are stamped (see FR-01.4). | M | W A I | `/capabilities` |
| FR-00.3 | Users can provide an image or document by: file picker (all); drag and drop onto the window (W); paste from clipboard (W); camera capture (A I); photo library (A I). | M | W A I | `POST /sessions` |
| FR-00.4 | Users can share an image into the app from the OS share sheet. | S | A I | `POST /sessions` |
| FR-00.5 | Before upload, the client checks size and MIME type against `capabilities.limits` (`max_upload_bytes`, `accepted_mime_types`) and rejects locally with specific copy. The server remains authoritative. | M | W A I | §5 Limits |
| FR-00.6 | The server validates by magic bytes, enforces pixel limits (50 MP) and PDF page limits, strips EXIF/GPS from every stored derivative, corrects orientation, and produces a preview with longest edge ≤ 2048 px. | M | B | `ImageAsset.exif_stripped` |
| FR-00.7 | A new session's default title is the source file name without extension. When there is none (camera or paste), it is a localised "Image · {date}" / «صورة · {date}». Users can rename it (FR-04.7). | M | W A I B | `title?` |
| FR-00.8 | The analysis and answer language defaults to the UI locale and can be changed per request without changing the UI locale. | M | W A I | `language?` |
| FR-00.9 | If an upload fails (network, 5xx, timeout), the client keeps the selected file in memory until the user retries or discards it. A capture is never silently lost. | M | W A I | – |
| FR-00.10 | Every error shown to users is mapped from `ErrorBody.code` to localised copy (see UX spec §11). `request_id` is shown in a secondary "Details" disclosure for support. | M | W A I | §4 Errors |
| FR-00.11 | Themes: Obsidian (dark, default), Paper (light), and a high-contrast variant of each. A "Match system" option is the default for light/dark. | M | W A I | tokens |
| FR-00.12 | The client respects OS reduced-motion, high-contrast and text-size settings without requiring in-app changes (see FR-05). | M | W A I | – |
| FR-00.13 | When `GET /health` reports `database: "unavailable"` or the API is unreachable, the client shows a global, non-blocking notice and disables actions that need the server. | M | W A I | `/health` |

### FR-01 Image Understanding

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-01.1 | Users can request a description (`kind=describe`) of the current session's image. The result is rendered as a **Plate**: plate number, title, reading (`summary`), numbered annotations (`objects`), tags. | M | W A I | `POST /analyses` |
| FR-01.2 | Measurements (`dimensions`, `aspect_ratio`, `orientation`, `mean_brightness`, `contrast`, `sharpness`, `dominant_colors`) are always shown, in the MetaStrip and in a "Measurements" section of the plate. They are real in every mode. | M | W A I | `ImageMeasurements` |
| FR-01.3 | Objects with a `box` are drawn as regions on the Stage and linked to their annotation in both directions (hover, focus or tap on either highlights both). Objects without a `box` are numbered but **not drawn**. The client never synthesises a region. | M | W A I | `DetectedObject.box` |
| FR-01.4 | Every plate carries a ProvenanceStamp (`provider`, `model`, `mode`, completion time, `duration_ms`). `basic` shows a **BASIC** stamp plus the note "No vision model configured". `demo` shows a **DEMO** stamp. Demo plates never appear in the same session as live or basic plates. | M | W A I | `ProviderRef` |
| FR-01.5 | In `basic` mode, the plate title reads "Measured image report" / «تقرير قياسات الصورة» and `summary` (if present) is shown as a measured report. The UI does not present it with the machine-voice treatment reserved for model output (no iris glyph). | M | W A I | `mode: basic` |
| FR-01.6 | When `quality.low_light`, `quality.blurry` or `quality.low_resolution` is true, the plate shows a warning Notice with retake guidance. On mobile it offers "Retake" / «أعد التصوير». | M | W A I | `QualityReport` |
| FR-01.7 | Server-provided `warnings[]` (already localised) are shown verbatim in a Notice above the annotations. | M | W A I | `warnings` |
| FR-01.8 | Users can run another analysis on the same session. Each completed or failed analysis becomes its own plate, ordered oldest to newest. The newest is expanded and earlier ones collapse to their header. | M | W A I | `analyses[]` |
| FR-01.9 | Confidence is displayed only when non-null, as a percentage with Western digits. A missing confidence is shown as nothing, never as a placeholder value. | M | W A I | `confidence` |
| FR-01.10 | **Exploded View**: an analysed image can be separated into Source, Perception (regions) and Text (OCR blocks) layers. Selecting a layer isolates it. Under reduced motion it is a flat layer toggle. Layers with no data are shown disabled with "Nothing detected in this layer". | S | W A I | – |
| FR-01.11 | A failed analysis (`status: failed`) renders as a plate with the error message, the provider stamp and a "Try again" action that creates a new analysis. | M | W A I | `Analysis.error` |
| FR-01.12 | Users can zoom (to 400%) and pan the Stage image; regions scale with the image. | S | W A I | – |
| FR-01.13 | PDF sessions show the first page on the Stage with the page count in the MetaStrip. Paging through rasterised pages is a Could. | M (first page) / C (paging) | W A I | `page_count` |

### FR-02 Visual Conversation

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-02.1 | Users can ask a question about the session image (1 to `max_question_chars`, default 2000). The composer shows a character count from 80% of the limit onwards and blocks submission over the limit. | M | W A I | `POST /messages` |
| FR-02.2 | Q&A renders as an **InterviewThread**: questions in display serif with running index (`Q1`, «س1»), answers in reading sans with the iris glyph and a ProvenanceStamp. No chat bubbles. | M | W A I | `Message` |
| FR-02.3 | The client does not send grounding context; the server applies the conversation rules (image preview, latest completed analysis summary and text, last 12 messages). The UI shows "Grounded in PL. 00n" under each answer when an analysis existed at the time it was asked. | M | B / W A I | §3 Conversation rules |
| FR-02.4 | The answer language follows the request `language`, which defaults to the UI locale and can be switched in the composer ("Answer in: العربية / English"). | M | W A I | `language` |
| FR-02.5 | When `vision.mode` is not `live`, answers come back with `mode: basic`. They state plainly that no vision model is configured and may quote extracted text or measurements. The UI stamps them **BASIC** and omits the iris glyph. | M | B W A I | `mode` |
| FR-02.6 | A failed exchange shows the user's question with the failed assistant entry beneath it (error message plus "Try again"). Retry submits the same content as a new message. The original question is never cleared. | M | W A I | `status: failed` |
| FR-02.7 | Suggested starter questions (static, localised, at most three, chosen by the latest analysis kind) appear above the composer when the thread is empty. | C | W A I | – |
| FR-02.8 | Each answer has "Read aloud" (FR-05.7) and "Copy" actions. | M | W A I | – |
| FR-02.9 | While a question is in flight, the composer is disabled. The question is shown immediately (optimistically) with a detent progress indicator and the status text "Looking for the answer…" / «أبحث عن الإجابة…». | M | W A I | – |

### FR-03 OCR & Document Intelligence

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-03.1 | Users can request text extraction (`kind=ocr`). The plate lists `text_blocks` in `line_index` order and offers the `full_text` view. | M | W A I B | `TextBlock` |
| FR-03.2 | Each block is rendered with direction from its `language` (`ar` → RTL, `en` → LTR, `mixed`/`null` → `dir="auto"` / first-strong detection), independently of UI direction. | M | W A I | `TextBlock.language` |
| FR-03.3 | Blocks with a `box` are drawn as Lumen text regions on the Stage and linked to their list entries (as FR-01.3). | M | W A I | `box` |
| FR-03.4 | Blocks with `confidence` below **0.60** are flagged "Low confidence" / «ثقة منخفضة» in text, not by colour alone. If `quality.ocr_mean_confidence` < 0.60, a plate-level Notice recommends checking against the original. | M | W A I | `confidence` |
| FR-03.5 | Users can copy the full text, copy a single block, and select text natively. | M | W A I | – |
| FR-03.6 | Users can request document structuring (`kind=document`). The plate shows `doc_type` and a field list (key, value, typed kind, confidence). Each value has a copy action. Typed values (`date`, `amount`, `phone`, `email`, `url`) are rendered with their Unicode direction isolated. | M | W A I B | `DocumentStructure` |
| FR-03.7 | For PDFs, processing covers up to `max_pdf_pages` (default 10). If the document has more pages, the plate shows "Only the first 10 pages were read" / «قُرئت أول 10 صفحات فقط». | M | B W A I | `max_pdf_pages` |
| FR-03.8 | Where a PDF has a native text layer, it is used in preference to OCR for that page, and provenance reflects it (e.g. `provider: "pdf_text"`). | S | B | `native_text` |
| FR-03.9 | When `ocr.mode` is `unavailable`, "Read text" and "Read document" are disabled with the provider `note`. | M | W A I | `/capabilities` |
| FR-03.10 | "Read aloud" reads `full_text` in block order, using a voice that matches each block's language where available (FR-05.7). | M | W A I | – |
| FR-03.11 | Handwriting is not claimed to be supported. When OCR returns no blocks, the plate says "No printed text was found" / «لم يُعثر على نص مطبوع» and suggests retaking. | M | W A I | – |

### FR-04 Visual History

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-04.1 | History lists the user's sessions, pinned first, then by `updated_at` descending. Each row shows a thumbnail, title, snippet, analysis and message counts, tags and a relative date. | M | W A I | `GET /sessions` |
| FR-04.2 | Lists paginate by cursor (`limit` 20). Loading the next page is triggered by an explicit "Show more" button. Scroll-triggered loading is allowed only alongside the button, never as the sole means. | M | W A I | `next_cursor` |
| FR-04.3 | Users can search by text (`q`). Target matching covers title, tags, summary and extracted text. Results update after a 300 ms debounce and announce the result count. | M | W A I B | `q` |
| FR-04.4 | Users can filter by pinned and by a single tag. | M | W A I | `pinned`, `tag` |
| FR-04.5 | Users can export a session (or a single analysis) as `txt`, `md` or `json`. JSON mirrors the API `Analysis` shape. Mobile uses the OS share sheet for the downloaded file. | M | W A I | `/export` |
| FR-04.6 | Users can delete a session after a confirmation dialog that names the session and states that deletion is permanent. Deletion cascades to analyses, messages and stored files. | M | W A I B | `DELETE /sessions/{id}` |
| FR-04.7 | Users can rename, pin/unpin and edit tags (≤ 10 tags, each ≤ 32 characters) from the session screen and from a history row's menu. | M | W A I | `PATCH /sessions/{id}` |
| FR-04.8 | Opening a session from History restores the Stage, all plates and the full thread. The route is deep-linkable on web (`/[locale]/s/[id]`). | M | W A I | `GET /sessions/{id}` |
| FR-04.9 | Bulk selection and bulk delete. | W | – | – |

### FR-05 Accessibility

Detailed standard: [`../design/ACCESSIBILITY_STANDARD.md`](../design/ACCESSIBILITY_STANDARD.md).

| ID | Requirement | Pri | Platforms |
|---|---|---|---|
| FR-05.1 | Every screen exposes landmarks and a heading hierarchy (web) or a semantics tree with headers and grouped nodes (Flutter) matching the visual structure and RTL reading order. | M | W A I |
| FR-05.2 | Every interactive element has an accessible name in the current UI language. Content is tagged with its own language (`lang` on web; `LocaleStringAttribute` on Flutter) so screen readers switch voices where supported. | M | W A I |
| FR-05.3 | All functionality is operable by keyboard (web, and hardware keyboards on tablets) with a visible focus ring (`focusRing` token, ≥ 2 px, ≥ 3:1). | M | W A I |
| FR-05.4 | Layout supports 200% text size without loss of content or function. Web reflows at 320 CSS px width without horizontal scrolling, except the Stage image, which may pan. | M | W A I |
| FR-05.5 | High-contrast themes (`obsidianContrast`, `paperContrast`) apply automatically from OS settings (`prefers-contrast: more`, iOS Increase Contrast) and manually from Settings. Windows `forced-colors` is supported. | M | W A I |
| FR-05.6 | Reduced motion follows the OS and an in-app override. Every motion collapses to a crossfade ≤ 120 ms and the iris becomes a static glyph plus text status. | M | W A I |
| FR-05.7 | Speech output ("Read aloud") uses the Web Speech API (web) or `flutter_tts` (mobile). The client detects at runtime whether a voice exists for the content language, offers rate control, and explains when no voice is available. It does not auto-play while a screen reader is active. | M | W A I |
| FR-05.8 | Analysis progress, completion, failure and new answers are announced through polite live regions (web) or `SemanticsService.announce` (Flutter), at most once per state change. | M | W A I |
| FR-05.9 | Honesty mode is part of the accessible name of every plate and answer (for example "Answer, basic mode, no vision model"). It is not conveyed by the stamp's visual style alone. | M | W A I |
| FR-05.10 | The latest plate's reading is exposed as the Stage image's accessible description. Regions are also available as a list (the annotations), so nothing is available only on the image. | M | W A I |
| FR-05.11 | Touch targets are at least 44×44 pt (iOS) / 48×48 dp (Android). Web pointer targets are at least 24×24 CSS px, with 44×44 for primary actions. | M | W A I |
| FR-05.12 | Haptic feedback (mobile) follows the OS setting and can be turned off in Settings. | S | A I |
| FR-05.13 | Single-character keyboard shortcuts are active only when focus is not in a text field, and can be turned off in Settings (WCAG 2.1.4). | M | W |
| FR-05.14 | No action relies on a path-based or multi-finger gesture alone. Each gesture has a single-tap or button equivalent (WCAG 2.5.1). | M | A I W |

### FR-06 Account & Privacy

| ID | Requirement | Pri | Platforms | Contract |
|---|---|---|---|---|
| FR-06.1 | Users can register with e-mail, password (10–128 characters), optional display name and locale. The sign-up screen states the privacy summary (FR-06.9) before submission. | M | W A I B | `/auth/register` |
| FR-06.2 | Users can sign in and sign out. Sign-out revokes the refresh token and clears cookies (web) or secure storage (mobile). | M | W A I B | `/auth/login`, `/auth/logout` |
| FR-06.3 | Access tokens refresh transparently. A refresh failure returns the user to sign-in with the intended destination preserved. | M | W A I | `/auth/refresh` |
| FR-06.4 | The web client uses `httpOnly` cookies and sends `X-AVA-CSRF: 1` on state-changing requests. The mobile client stores the refresh token only in platform secure storage (Keychain / Keystore-backed). | M | W A I | §1 Auth |
| FR-06.5 | Users can edit their display name and locale. | M | W A I | `PATCH /me` |
| FR-06.6 | Users can delete their account from Settings after a confirmation step that requires typing their e-mail address. Deletion cascades to all sessions and files and signs out every device. | M | W A I B | `DELETE /me` |
| FR-06.7 | Password reset by e-mail. | S | W A I B | **Not in API v1.** Requires an e-mail delivery decision (free-first: self-hosted SMTP or a free tier) |
| FR-06.8 | E-mail verification. | C | B | Not in API v1 |
| FR-06.9 | Settings → Privacy shows, in plain language: what is stored, that EXIF/GPS is stripped, that content is never used for training without explicit consent, which AI providers are configured (from `/capabilities`), and how to delete data. | M | W A I | `/capabilities` |
| FR-06.10 | No content (image, text, question, answer) is sent to analytics or crash reporting. Crash reports, if enabled, contain stack traces and `request_id` only. | M | W A I | – |

## 3. Non-functional requirements

All targets are **targets**, to be measured on the reference environments in §5.

### Performance

| ID | Requirement |
|---|---|
| NFR-PERF-1 | Web `/[locale]` and `/[locale]/s/[id]`: LCP ≤ 2.5 s and INP ≤ 200 ms at p75 on a mid-tier mobile device over 4G. CLS ≤ 0.1. |
| NFR-PERF-2 | The initial route's JavaScript is ≤ 200 KB gzipped, excluding fonts. The WebGL iris chunk is lazy-loaded after first paint and never blocks interaction. |
| NFR-PERF-3 | Server ingest (validate, strip, preview) of a 12 MP JPEG: p95 ≤ 1.5 s, excluding network transfer. |
| NFR-PERF-4 | `basic` describe: p95 ≤ 2 s. Tesseract OCR of one A4 page at preview resolution: p95 ≤ 8 s on 4 vCPU. Live VLM describe: p95 ≤ 30 s on the reference GPU host. These are **product ceilings**. The stricter per-model promotion gates in [`../architecture/AI_MODEL_EVALUATION.md`](../architecture/AI_MODEL_EVALUATION.md) §9.2 (proposed OCR p95 ≤ 5 s/page, VLM describe p95 ≤ 8 s on T1) govern which model becomes the default. |
| NFR-PERF-5 | The client shows acknowledgement within 100 ms of any action, a status text by 1 s, and elapsed time plus a Cancel option after 10 s (see Interaction Guidelines §8). |
| NFR-PERF-6 | Mobile cold start to interactive ≤ 2.5 s on a mid-range Android device. Iris and overlay animations hold 60 fps, with frame build ≤ 8 ms. |

### Security (detail in [`../security/SECURITY_AND_PRIVACY.md`](../security/SECURITY_AND_PRIVACY.md))

| ID | Requirement |
|---|---|
| NFR-SEC-1 | Authentication and session management as in API spec §1 (Argon2id, 15 min JWT, rotating hashed refresh tokens with family revocation). |
| NFR-SEC-2 | Every resource query is scoped to the authenticated owner. Resources belonging to other users return 404. |
| NFR-SEC-3 | Upload hardening: magic-byte type check, 50 MP pixel cap, PDF page cap, size cap, metadata stripping, files stored outside any web root under random identifiers. |
| NFR-SEC-4 | AI provider base URLs come only from operator configuration, never from user input. Outbound calls have timeouts and do not follow redirects. |
| NFR-SEC-5 | Rate limits as API spec §5. Responses include `Retry-After`. |
| NFR-SEC-6 | Secrets only come from the environment or a secret store and are never committed. CI includes secret scanning and dependency auditing. |
| NFR-SEC-7 | Target: OWASP ASVS v4 Level 1 across the application, Level 2 for authentication and session management, verified before v1.0. |

### Privacy

| ID | Requirement |
|---|---|
| NFR-PRIV-1 | EXIF/GPS and other embedded metadata are removed from every stored derivative (`exif_stripped: true`). |
| NFR-PRIV-2 | No user content is used for model training or evaluation without explicit, separate, revocable opt-in. The default is off, and no such pipeline exists in the MVP. |
| NFR-PRIV-3 | Logs never contain image bytes, extracted text, questions, answers, passwords or tokens. |
| NFR-PRIV-4 | Session and account deletion are hard deletes of database rows and files at request time. Backup caveats are disclosed ([`../security/DATA_RETENTION_POLICY.md`](../security/DATA_RETENTION_POLICY.md)). |
| NFR-PRIV-5 | When a configured provider sends content off the operator's infrastructure (e.g. a hosted `openai_compatible` endpoint), `/capabilities.note` and Settings → Privacy disclose it. |

### Accessibility

| ID | Requirement |
|---|---|
| NFR-A11Y-1 | WCAG 2.2 Level AA conformance on web. The equivalent success criteria apply on mobile. |
| NFR-A11Y-2 | Core flows are verified with VoiceOver (iOS, macOS), TalkBack (Android) and NVDA (Windows) in both Arabic and English before Beta exit. |
| NFR-A11Y-3 | Token contrast pairs in `tokens.json → contrastPairs` hold in all four palettes. This is checked in CI by the token build. |

### Internationalisation

| ID | Requirement |
|---|---|
| NFR-I18N-1 | All UI strings are externalised. Strings are never concatenated: messages use ICU MessageFormat (web) or ARB (Flutter) with full Arabic plural categories (`zero`, `one`, `two`, `few`, `many`, `other`). |
| NFR-I18N-2 | Layout uses logical properties only (`margin-inline-start`, `EdgeInsetsDirectional`). Images, iris rotation and media timelines do not mirror. |
| NFR-I18N-3 | Technical metadata (dimensions, sizes, confidence, plate numbers, IDs) uses Western digits in both locales. Prose numerals follow locale formatting through `Intl`. |
| NFR-I18N-4 | User-generated and model-generated text is rendered with bidi isolation (`<bdi>` / `dir="auto"`; Flutter `TextDirection` detection) so mixed Arabic/English stays in logical order. |

### Reliability

| ID | Requirement |
|---|---|
| NFR-REL-1 | A user's question is never lost: failures persist the user message and a failed assistant message (API §3). |
| NFR-REL-2 | Provider errors map to 502/503/504 with safe messages. The API never returns 500 for a predictable provider failure. |
| NFR-REL-3 | Availability target for Beta: best effort, single region. A v1.0 SLO (proposed 99.5% monthly) is a founder decision. |

### Cost

| ID | Requirement |
|---|---|
| NFR-COST-1 | The default configuration uses no paid services: self-hosted models, Tesseract, PostgreSQL and local or S3-compatible self-hosted storage. |
| NFR-COST-2 | Any paid provider is opt-in through environment configuration, isolated behind the `ava_ai` provider abstraction, and visible in `/capabilities`. |

### Observability and maintainability

| ID | Requirement |
|---|---|
| NFR-OBS-1 | Every request carries `X-Request-ID`, and structured logs include it. Metrics cover request latency, analysis latency per provider and mode, error code counts and rate-limit hits. |
| NFR-MAINT-1 | Clients derive types from `packages/shared-contracts/openapi.json`. Contract drift fails CI. |
| NFR-MAINT-2 | Design values come only from `packages/design-tokens/tokens.json` via generated files. Hard-coded colours, durations or spacing in components fail lint review. |
| NFR-MAINT-3 | API business logic imports only `ava_ai.contracts` and the orchestrator, never a concrete provider. |

### Compatibility

| ID | Requirement |
|---|---|
| NFR-COMPAT-1 | Web: the latest two major versions of Chrome, Edge, Firefox and Safari (macOS and iOS). Without WebGL the app is fully functional with the SVG iris. |
| NFR-COMPAT-2 | Mobile: iOS 15+ and Android 8.0 (API 26)+, subject to the Flutter SDK minimums at build time. |

## 4. Out of scope for the MVP

| Item | Reason / where it goes |
|---|---|
| Continuous / live camera analysis | Needs a streaming contract and on-device inference. Future (MVP_SCOPE §4) |
| Dedicated object detector and localisation | `capabilities.detection` is reserved and usually `unavailable`. Future |
| Chart understanding (data extraction from charts) | Future. The VLM may describe a chart generically, without data claims |
| Collections / folders | Tags and pins are the MVP organisation. Future |
| Sharing, public links, collaboration | Privacy surface. Future |
| Offline analysis / on-device models | Future. The MVP needs connectivity |
| Asynchronous job queue | `Analysis.status` values `pending`/`processing` are reserved for API v2 |
| Face recognition or identification of people | Not planned (ethical and legal risk) |
| Handwriting recognition quality claims | Tesseract baseline limitation |
| Dedicated translation feature | Answers may translate via the VLM, without quality claims |
| Bulk operations in History | Post-MVP |
| Full-account data export endpoint | Gap. Per-session export exists. Planned for Beta (Data Retention Policy §6) |
| Payments, subscriptions, ads | Free-first. Business model is a founder decision |
| Social sign-in, SSO, MFA | Post-MVP. MFA is targeted for v1.0 |

## 5. Reference environments (for NFR measurement)

| Name | Spec |
|---|---|
| Mid-tier mobile | Android device in the class of Samsung Galaxy A54 / Pixel 6a, Chrome stable, throttled "Fast 4G" |
| Reference CPU host | 4 vCPU, 8 GB RAM, Linux, Tesseract 5.x with `ara+eng` |
| Reference GPU host | Single 24 GB consumer GPU, Ollama or vLLM serving a ~7B Qwen-VL-family model (candidate) |

## 6. Assumptions

- A1. Account required for all session features (no guest mode in API v1).
- A2. The low-confidence threshold (0.60) is a starting value, to be calibrated against Tesseract output on an Arabic test set during MVP hardening.
- A3. Server-side search over extracted text (FR-04.3) is a target. The API defines `q` but not its matched fields.
- A4. Reference hardware in §5 is indicative and chosen so that free self-hosting is realistic.
- A5. Plate numbering is the analysis ordinal within a session (`PL. 001`, `PL. 002`…), derived client-side from `analyses[]` order. A global per-user counter would need an API change.
