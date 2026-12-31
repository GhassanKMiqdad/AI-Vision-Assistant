# UX Specification

> Status: **Draft v1.0**. This is the target screen-level behaviour for web and mobile. Visual rules: [`../design/DESIGN_SYSTEM_SPECIFICATION.md`](../design/DESIGN_SYSTEM_SPECIFICATION.md). Motion: [`../design/MOTION_DESIGN_GUIDELINES.md`](../design/MOTION_DESIGN_GUIDELINES.md). Interaction: [`../design/INTERACTION_GUIDELINES.md`](../design/INTERACTION_GUIDELINES.md). Requirements: [`PRODUCT_REQUIREMENTS_DOCUMENT.md`](./PRODUCT_REQUIREMENTS_DOCUMENT.md).

## 1. Conventions

- **Regions.** The workspace is a light table with two regions:
  - **Stage**: the framed image, regions and the iris.
  - **Reading**: plates, annotations and the interview thread.

  "Start" and "end" are logical (inline-start is the right side in Arabic).
- **States.** Every screen specifies `loading`, `empty`, `error` and `success`. Additional states are listed where they apply.
- **Copy.** Samples are given as EN / AR. Final strings live in locale files (`ar` is the source of truth for tone; English is not a literal back-translation). Placeholders use ICU syntax (`{count}`).
- **Digits.** Technical metadata uses Western digits in both locales (`4032×3024`, `52%`, `PL. 003`). Prose follows the locale.
- **Loading.** Skeleton shimmer is forbidden (Creative Direction §3.5). Loading is shown with the iris or detent indicator plus status text, and space is reserved without fake content.

## 2. Global shell

### Purpose

Persistent orientation (where am I, which language, which mode) and the global notice area.

### Layout

- **Web header** (height 56 px compact, 64 px ≥ medium; hairline bottom border):
  - Inline-start: Iris mark (24 px) and the wordmark "AI Vision Assistant" / «مساعد الرؤية بالذكاء الاصطناعي». At compact widths the wordmark is hidden, but the accessible name is kept.
  - Then the nav: Look, History.
  - Inline-end: language switch (`EN` when in Arabic, «ع» when in English, each with a full accessible name), theme menu, account menu.
- **Global notice slot** directly below the header, full width, used for: offline, API unreachable, demo deployment, session expired. At most one global notice is visible at a time, in this priority order: offline > API unreachable > session expired > demo.
- **Mobile:** an app bar per screen, a bottom navigation bar with three tabs, and the same global notice slot under the app bar.

### Capability awareness

On load and reconnect the shell fetches `/capabilities` and stores it in client state. When `vision.mode` is `basic`, the header shows a persistent micro-label `BASIC` / «أساسي» next to the iris mark. Its tooltip and accessible description read "No vision model configured".

## 3. Workspace / Look (`/[locale]`, mobile "Look" tab)

### Purpose

Start a new session. This is the screen's one hero moment: the iris on the empty Stage.

### Layout

| Breakpoint | Stage | Reading |
|---|---|---|
| compact (< 720) | Full width. Iris centred at 160 px. The upload actions sit below it. | Recent sessions (3 rows) under the actions, signed-in only |
| medium (720–1079) | Columns 1–5 of 8 | Columns 6–8: tagline, short "What it does" list, recent sessions |
| expanded (≥ 1080) | Columns 1–7 of 12, iris at 280 px (WebGL hero when allowed) | Columns 8–12 |

In RTL, the Stage occupies the right side.

### Components

Iris (hero), Viewfinder (empty brackets), primary Button "Choose image" / «اختر صورة», secondary "Paste" (web; visible only when the Clipboard API is available), mobile iris capture Button + "Choose from photos", HistoryIndex rows (recent), Notice.

### States

| State | Iris | Content | Copy (EN / AR) |
|---|---|---|---|
| empty / idle (signed in) | `idle` 0.18, breathing | Drop target hint | "Drop an image or document, or choose one." / «أفلِت صورة أو مستندًا هنا، أو اختر واحدًا.» |
| signed out | `idle` | Tagline, one-line explanation, sign-in and create-account links; upload still allowed (held until sign-in) | "SEE. UNDERSTAND. EXPLORE." / «انظر. افهم. استكشف.» + "Describe images, read Arabic and English text, and ask questions about what you see." / «صِف الصور، واقرأ النصوص العربية والإنجليزية، واسأل عمّا تراه.» |
| armed (drag over / capture pressed) | `armed` 0.55 | Brackets tighten and the hint changes | "Drop to look" / «أفلِت للبدء» |
| uploading | `ingest` pre-roll: holds at 0.55 with a detent progress ring | Status text with file name | "Uploading {name}…" / «جارٍ رفع {name}…» |
| ingest success | `ingest` 1.0 → route to `/s/[id]` | Image focus-pulls in | (announced) "Image received" / «استُلمت الصورة» |
| error | `error` 0.35 + tremor | Notice (danger) under the Stage with a retry or "Choose another" | See §11 |
| capabilities all unavailable | `idle` static | Notice explaining that analysis is not configured. Upload is still allowed (measurements are always real). | "Analysis isn't configured on this server. You can still upload and see image measurements." / «التحليل غير مُهيّأ على هذا الخادم. ما زال بإمكانك رفع الصور ومعرفة قياساتها.» |

### Edge cases

- Multiple files dropped: only the first is accepted, with the notice "One file at a time for now." / «ملف واحد في كل مرة حاليًا.»
- A non-image drag (text or a link) does not arm the iris.
- A paste with no image on the clipboard shows the inline hint "No image found on the clipboard." / «لا توجد صورة في الحافظة.»
- HEIC from iOS (not accepted by the API): the mobile client converts to JPEG before upload. On web, HEIC is rejected client-side with the type copy (§11).

## 4. Camera and Confirm (mobile)

### Purpose

Capture a photo framed as "the machine is looking".

### Layout

- Full-bleed preview with Viewfinder brackets inset by `space.5`.
- The iris capture button (72 dp, round) is centred at the bottom.
- Flash toggle at inline-start, close at inline-end (top). The camera preview is never mirrored for RTL.

### States

| State | Behaviour | Copy |
|---|---|---|
| permission not asked | Explainer before the OS prompt | "To take a photo, allow camera access. Photos are only uploaded when you choose 'Use photo'." / «لالتقاط صورة، اسمح بالوصول إلى الكاميرا. لا تُرفع الصور إلا عند اختيار "استخدم الصورة".» |
| permission denied | Notice with "Open settings" and "Choose from photos" instead | "Camera access is off. You can turn it on in Settings or choose a photo instead." / «الوصول إلى الكاميرا متوقف. فعّله من الإعدادات أو اختر صورة بدلًا من ذلك.» |
| ready | Iris capture button `idle` | Accessible name "Capture image" / «التقاط صورة» |
| capturing | Iris `armed` → `ingest`, light haptic | – |
| confirm | Still preview; "Use photo" (primary), "Retake" | «استخدم الصورة» / «أعد التصوير» |
| low light hint (live, Could) | A non-blocking hint if the exposure estimate is low | "It's dark here. Try more light." / «المكان مظلم. جرّب إضاءة أكثر.» |

## 5. Session: Stage (`/[locale]/s/[id]`, mobile Session)

### Purpose

Show the image as perceived: framed, measured, with only the regions the model returned.

### Layout

- **Viewfinder** brackets and crop marks around the image, which is fitted (contained, never cropped) on the `sunken` surface with the 1-step tonal vignette.
- **MetaStrip** under the image (micro type): `4032×3024 · 2.1 MB · JPEG · LANDSCAPE`. PDFs add `PDF · 3 PAGES`; Arabic shows «أفقي» for landscape, «صفحات 3». Values come from `ImageAsset` and `measurements`.
- **Stage toolbar** (end-aligned; icon buttons with tooltips): Zoom in/out (Should), Fit, Exploded View (Should), layer visibility. On compact widths the toolbar overflows into a menu.
- **RegionOverlay** for the expanded plate only. Regions of collapsed plates are hidden.
- **Compact:** the Stage pins at the top at `min(45vh, fitted height)`. When the Reading scrolls past the first plate header, or when the keyboard opens, the Stage collapses to a 96 px thumbnail bar (tap to expand). At text scale ≥ 160% it starts collapsed.

### States

| State | Stage behaviour |
|---|---|
| loading (`GET /sessions/{id}`) | Viewfinder brackets visible, iris glyph at centre in `analysing` detent, status "Opening session…" / «جارٍ فتح الجلسة…». No placeholder image. |
| image loading failed | Brackets plus the message "The image couldn't be loaded." / «تعذّر تحميل الصورة.» and a "Retry" action. The Reading still renders. |
| no analyses yet | Image framed, no overlay. The iris recedes to the header. |
| analysing | A Lumen scan line sweeps the image (once per `cinematic` 720 ms); iris (header) in `analysing`. |
| resolved | Regions ink-draw for the expanded plate. Hovering, focusing or tapping a region highlights the matching annotation. |
| zoomed (Should) | Pan by drag; regions scale. "Fit" resets. Region focus from an annotation zooms to the region bounds plus a 15% margin. |

### Edge cases

- **Tiny regions** (w or h < 2% of the image): draw a 12 px minimum hit target centred on the region, keeping the visual stroke true to size.
- **Overlapping regions:** stack by area (largest at the back). Keyboard focus follows annotation order, not geometry.
- **Extreme aspect ratios** (> 4:1): fit by width and allow vertical pan. The MetaStrip shows the true ratio.
- **PDF:** first page shown; boxes refer to the preview of that page only.

## 6. Session: Reading (plates)

### Purpose

Present each analysis as an atlas Plate, ordered oldest to newest, with the newest expanded.

### Layout (top to bottom, inside the Reading column)

1. **Session header:** title (editable inline; pencil button), tags, pin toggle, session menu (Export, Delete).
2. **Analysis actions** (Button group): "Describe" «صِف» · "Read text" «اقرأ النص» · "Read document" «حلّل المستند». Unavailable kinds are disabled and carry the provider `note` as their description. In `basic` vision mode, Describe is relabelled "Measure image" «قِس الصورة».
3. **Plates.** Each plate has a **margin column** (≥ expanded) holding the plate number, time and ProvenanceStamp. On compact and medium widths these sit inline above the title.
4. **Interview thread** (§7) and composer.

### Plate anatomy

| Part | Describe | Read text (OCR) | Read document | Basic |
|---|---|---|---|---|
| Number | `PL. 001` / «لوحة 001» | same | same | same |
| Title (display serif) | "Description" / «وصف» | "Extracted text" / «النص المستخرج» | Document type, e.g. "Receipt" / «إيصال», else "Document" / «مستند» | "Measured image report" / «تقرير قياسات الصورة» |
| Reading | `summary` | First 2 lines of `full_text` + "{n} lines" | `summary` or "{n} fields found" | Measured report text |
| Notices | `warnings`, quality | + low-confidence (FR-03.4) | + page truncation (FR-03.7) | Basic info Notice (always) |
| Findings | `objects` ①… | `text_blocks` ①… with per-block direction | `fields` (key, value, kind, confidence) | none |
| Measurements | Collapsible section | same | same | Expanded by default |
| Tags | `tags` | – | – | – |
| Actions | Copy reading · Read aloud | Copy all · Read aloud · Show as paragraph / lines | Copy field · Copy all · Read aloud | Copy |
| Stamp | `PROVIDER · MODEL · MODE · 6.4 s` | same | same | `BASIC` stamp + "No vision model configured" |

### States

| State | Presentation | Copy |
|---|---|---|
| empty (no plates) | One quiet paragraph above the action group | "Choose what to do with this image." / «اختر ما تريد فعله بهذه الصورة.» |
| analysing | A new plate shell with number and title, the detent indicator and status text. Nothing below the title (no fake rows). | Describe "Looking at the image…" / «جارٍ فحص الصورة…»; OCR "Reading text…" / «جارٍ قراءة النص…»; Document "Reading the document…" / «جارٍ تحليل المستند…» |
| long wait (> 10 s) | Elapsed seconds after the status text; "Cancel" link | "Still working · 14 s" / «ما زال العمل جاريًا · 14 ث» |
| success | Plate focus-pulls in; annotations reveal with stagger (max 8 staggered, then the rest at once) | Announced (FR-05.8) |
| failed | Plate with a danger Notice, stamp and "Try again" | From §11 by `error.code` |
| demo | DEMO stamp on every plate plus the global demo notice | "Demo data. Not derived from your image." / «بيانات توضيحية، غير مستخرجة من صورتك.» |
| no objects (describe, live) | Reading only; the findings section is omitted | – |
| no text (OCR) | Plate with message and retake hint | "No printed text was found." / «لم يُعثر على نص مطبوع.» |

### RTL behaviour

- Plate content follows the UI direction, but each TextBlock or field value sets its own direction (FR-03.2).
- Annotation numbers sit at inline-start. Leader lines connect to regions on the Stage side, so in Arabic they run toward the right.
- Copy buttons sit at inline-end of each row.

### Edge cases

- **Very long summary** (> 1200 characters): clamp to 8 lines with "Read more" / «اقرأ المزيد». Screen readers get the full text (the clamp is visual only).
- **More than 50 text blocks:** paginate the list in groups of 50 with "Show next 50" / «اعرض الخمسين التالية».
- **Mixed-language block** (`language: "mixed"`): `dir="auto"`, with `lang` omitted on the block so the screen reader uses document language detection.
- **Confidence null for all blocks:** no confidence UI and no low-confidence notice.

## 7. Session: Interview thread

### Purpose

Q&A about the image in an annotated-interview form, not chat bubbles.

### Layout

- Heading "Questions" / «أسئلة».
- Each exchange:
  - Question: `Q1` / «س1» micro index at inline-start, question in display serif (`title` size on compact, `displayM` on ≥ expanded for the first line only).
  - Answer: iris glyph (Iris violet), body text, then ProvenanceStamp and "Grounded in PL. 002" / «مستند إلى لوحة 002». Actions: Copy, Read aloud.
- **Composer**, pinned to the bottom of the Reading (mobile: above the keyboard):
  - Multiline input (1 to 6 lines, then scrolls).
  - "Answer in" language selector (compact segmented control).
  - Send button.
  - Character counter from 80% of the limit.

### States

| State | Presentation | Copy |
|---|---|---|
| empty | Placeholder and, if enabled, up to three suggested questions | Placeholder "Ask about this image…" / «اسأل عن هذه الصورة…» |
| sending | Question appears at once; a detent indicator under it; composer disabled | "Looking for the answer…" / «أبحث عن الإجابة…» |
| answered (live) | Answer with iris glyph | – |
| answered (basic) | Answer without iris glyph, BASIC stamp | Server copy, e.g. "No vision model is configured, so I can't see the image. Here is the extracted text that matches your question: …" |
| failed | Question kept; failed entry with error copy and "Try again" | §11 |
| over limit | Send disabled; counter in danger colour with text | "{count} characters over the limit" / «تجاوزت الحد بـ {count} حرفًا» |

### Edge cases

- Enter sends and Shift+Enter inserts a newline (web). On mobile, the return key inserts a newline and Send is explicit.
- Pasting an image into the composer offers "Start a new session with this image?" and never attaches it to the current session.
- The thread is long-lived: render the last 20 exchanges, with "Show earlier questions" above them.

## 8. Exploded View (Should)

### Purpose

Transparency: separate what the machine detected from the photo.

### Layout

Three layers stacked with perspective tilt: **Source** «المصدر», **Perception** «الإدراك» (object regions), **Text** «النص» (OCR regions). A layer selector (radio group) sits under the Stage, and selecting a layer isolates it.

### States

- A layer with no data is disabled, with the description "Nothing detected in this layer" / «لم يُكتشف شيء في هذه الطبقة».
- Reduced motion: no tilt; the selector switches flat layers with a crossfade.
- Exit with "Close layers" or Esc.

## 9. History (`/[locale]/history`, mobile History tab)

### Purpose

The index of everything looked at. Hero moment: the index itself.

### Layout

- `h1` "History" / «السجل».
- Search field with a clear button.
- Filter chips: "Pinned" «المثبّتة», tag selector.
- Sections "Pinned" and "All sessions" / «كل الجلسات».
- **Row anatomy (HistoryIndex):**
  - Thumbnail (64 px, inside mini viewfinder brackets).
  - Index number (micro, mono).
  - Title (`title`), snippet (`small`, 2 lines), tags, counts ("3 plates · 5 questions" / «3 لوحات · 5 أسئلة»; ICU plurals), relative date.
  - Overflow menu (Rename, Pin, Tags, Export, Delete).
- Hairline separators, not cards.

### States

| State | Presentation | Copy |
|---|---|---|
| loading | Index heading and search visible; status line "Loading history…" with the detent glyph. No placeholder rows. | «جارٍ تحميل السجل…» |
| empty (no sessions) | One paragraph and a "Look at an image" button | "No sessions yet. Everything you look at is kept here until you delete it." / «لا توجد جلسات بعد. كل ما تنظر إليه يُحفظ هنا حتى تحذفه.» |
| empty (no results) | Message and a clear action | "No sessions match '{q}'." / «لا توجد جلسات تطابق "{q}".» |
| error | Notice with Retry | §11 |
| success | Rows; "Show more" button when `next_cursor` is set | "Show more" / «اعرض المزيد» |
| deleting | The row dims and its actions are disabled; on 204 it collapses (Motion: exit) | Announced "Session deleted" / «حُذفت الجلسة» |

### Edge cases

- When a session is deleted from its own page, History removes it on return without a refetch.
- Search is debounced by 300 ms, then a polite announcement: "{count} sessions found" / «عُثر على {count} جلسة» (ICU plurals).
- An untitled session displays its default title (FR-00.7).

## 10. Settings (`/[locale]/settings`, mobile Settings tab)

| Section | Controls | Notes |
|---|---|---|
| Profile | Display name (text field), e-mail (read-only) | `PATCH /me` on blur, with a "Saved" confirmation |
| Language | Interface language (العربية / English); default answer language (follow interface / Arabic / English) | Changing the interface language navigates to the other locale route |
| Appearance | Theme: Match system · Obsidian · Paper; Contrast: Match system · Standard · High | Live preview, no reload |
| Accessibility | Reduce motion: Match system · On · Off; Keyboard shortcuts: On/Off (web); Haptics: On/Off (mobile); Read-aloud voice (per language; lists detected voices); Speech rate (0.5×–2×); Announce uncertain lines: On/Off | Voice list shows "No Arabic voice found on this device" when none is detected (ACCESSIBILITY_STANDARD §7) |
| Privacy | Plain-language summary; configured providers (from `/capabilities`: provider, model, mode, `note`); "Your images are never used to train models." | FR-06.9 |
| Account | Sign out; Delete account (danger zone) | Destructive dialog (§12.3) |

States: loading (section skeleton without fake values, i.e. labels only), error per section, success with a per-field "Saved" / «تم الحفظ» confirmation.

## 11. Error and status copy catalogue

Keyed by `ErrorBody.code`. When the server provides a localised `message` that is safe to show, it may replace the generic copy, except for `internal_error`, which always uses the generic copy.

| Code | EN | AR | Action |
|---|---|---|---|
| `bad_request` | "Something in the request wasn't right. Try again." | «حدث خطأ في الطلب. حاول مرة أخرى.» | Retry |
| `unauthorized` | "Please sign in again. Your sessions are safe." | «يُرجى تسجيل الدخول مرة أخرى. جلساتك محفوظة.» | To sign-in with `next` |
| `forbidden` | "This action isn't allowed." | «هذا الإجراء غير مسموح.» | – |
| `not_found` | "This session doesn't exist or was deleted." | «هذه الجلسة غير موجودة أو حُذفت.» | To History |
| `conflict` (register) | "An account with this e-mail already exists. Sign in instead?" | «يوجد حساب بهذا البريد الإلكتروني. هل تريد تسجيل الدخول؟» | Link to sign-in |
| `file_too_large` | "This file is larger than {max} MB. Choose a smaller file." | «حجم هذا الملف أكبر من {max} ميغابايت. اختر ملفًا أصغر.» | Choose another |
| `unsupported_media_type` | "This file type isn't supported. Use JPEG, PNG, WebP or PDF." | «نوع الملف غير مدعوم. استخدم JPEG أو PNG أو WebP أو PDF.» | Choose another |
| `invalid_image` | "We couldn't open this image. It may be damaged or too large in pixels." | «تعذّر فتح هذه الصورة. قد تكون تالفة أو أبعادها كبيرة جدًا.» | Choose another |
| `validation_error` | Field-level messages from `details` | Field-level | Inline on fields |
| `rate_limited` | "You've reached the hourly limit. Try again in {minutes} minutes." | «بلغت الحد المسموح به لهذه الساعة. حاول مجددًا بعد {minutes} دقيقة.» | Countdown |
| `provider_error` | "The model returned something we couldn't use. Your image is saved. Try again." | «أعاد النموذج نتيجة غير صالحة. صورتك محفوظة، حاول مرة أخرى.» | Retry |
| `provider_unavailable` | "The analysis service isn't available right now." + provider `note` | «خدمة التحليل غير متاحة حاليًا.» | Retry later |
| `provider_timeout` | "The model took too long to respond. Your image is saved. Try again." | «استغرق النموذج وقتًا أطول من المتوقع. صورتك محفوظة، حاول مرة أخرى.» | Retry |
| `internal_error` | "Something went wrong on our side. Try again in a moment." | «حدث خطأ من جهتنا. حاول مرة أخرى بعد قليل.» | Retry; show `request_id` under "Details" |
| network failure | "Couldn't reach the server. Check your connection." | «تعذّر الوصول إلى الخادم. تحقّق من اتصالك.» | Retry |
| offline | "You're offline. New analyses need a connection." | «أنت غير متصل بالإنترنت. التحليلات الجديدة تحتاج إلى اتصال.» | – |

Status strings: "Copied" «نُسخ» · "Saved" «تم الحفظ» · "Session deleted" «حُذفت الجلسة» · "Back online" «عاد الاتصال».

## 12. Authentication screens and dialogs

### 12.1 Sign in (`/[locale]/sign-in`)

- **Layout:** a single column (max 400 px) centred on compact screens, or positioned at the Stage location with the iris mark on larger screens. Fields: e-mail, password (with show/hide toggle), primary "Sign in" «تسجيل الدخول», link "Create account" «إنشاء حساب», language switch.
- **States:**
  - submitting: button shows the detent indicator, fields stay readable.
  - error 401: "E-mail or password is incorrect." / «البريد الإلكتروني أو كلمة المرور غير صحيحة.» This copy is generic: it never reveals which one was wrong.
  - 429: rate-limit copy.
- **Edge cases:**
  - Autofill and password managers are supported (`autocomplete="email"`, `current-password`).
  - E-mail fields are always LTR (`dir="ltr"`) even in Arabic, with the label aligned to inline-start.
  - Without password reset (FR-06.7 pending), there is no "Forgot password" link, rather than a dead one.

### 12.2 Sign up (`/[locale]/sign-up`)

- Fields: display name (optional), e-mail, password with a live rule hint ("At least 10 characters" / «10 أحرف على الأقل»), interface language (defaults to current).
- A privacy summary sits above the button: "We strip location data from your photos and never use your images to train models. You can delete everything at any time." / «نزيل بيانات الموقع من صورك، ولا نستخدم صورك لتدريب النماذج أبدًا، ويمكنك حذف كل شيء في أي وقت.»
- 409 shows the `conflict` copy (§11).

### 12.3 Destructive dialogs

| Dialog | Title | Body | Confirm | Cancel |
|---|---|---|---|---|
| Delete session | "Delete '{title}'?" / «حذف "{title}"؟» | "The image, its plates and the conversation will be permanently deleted. This can't be undone." / «ستُحذف الصورة ولوحاتها والمحادثة نهائيًا، ولا يمكن التراجع عن ذلك.» | "Delete session" / «حذف الجلسة» (danger) | "Keep" / «إبقاء» |
| Delete account | "Delete your account?" / «حذف حسابك؟» | "This permanently deletes your account, {count} sessions and all their images. This can't be undone. Type your e-mail to confirm." / «سيُحذف حسابك و{count} جلسة وجميع صورها نهائيًا، ولا يمكن التراجع عن ذلك. اكتب بريدك الإلكتروني للتأكيد.» | "Delete account" (enabled only when the e-mail matches) | "Cancel" / «إلغاء» |

Initial focus goes to Cancel or Keep. Esc and a tap on the scrim cancel. See Interaction Guidelines §10.

## 13. Not found and global error

- **Not found:** an iris in `error` at rest (static), "We couldn't find that." / «لم نعثر على ما تبحث عنه.», plus links to Look and History.
- **Global error boundary:** "Something went wrong on our side." with "Reload" and the `request_id` (if known) under "Details".

## 14. Assumptions

- A1. The 0.60 low-confidence threshold and the 8-item annotation stagger cap are starting values.
- A2. HEIC conversion on mobile happens client-side before upload, because the API does not accept HEIC.
- A3. "Cancel" on long waits aborts the client request only. A v1 synchronous analysis may still complete server-side and will appear on reload. The UI states this: "If it finishes, it will appear in this session." / «إذا اكتمل، سيظهر في هذه الجلسة.»
- A4. Suggested questions are static strings, not model-generated, so they never imply that the model has seen anything.
