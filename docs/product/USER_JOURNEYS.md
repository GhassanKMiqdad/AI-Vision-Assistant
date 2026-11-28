# User Journeys

> Status: **Draft v1.0**. These are target journeys for the MVP. Each step references the requirement it exercises (PRD IDs) and the expected system state. Iris states are defined in [`../design/MOTION_DESIGN_GUIDELINES.md`](../design/MOTION_DESIGN_GUIDELINES.md) §3. Copy is indicative; the final strings live in the UX spec and locale files.

Notation: **U** = user action, **S** = system response, **A11y** = what a screen-reader user perceives.

---

## J1. First look on the web (happy path, live vision)

**Persona:** P5 Daniel · **Platform:** web, desktop · **Precondition:** `vision.mode = live`, `ocr.mode = live`.

| # | Step | Detail | Refs |
|---|---|---|---|
| 1 | U opens `/` | S redirects to `/ar` (default) unless a stored locale preference says `en`. The Stage shows the idle iris (aperture 0.18, breathing) and the tagline «انظر. افهم. استكشف.» | FR-00.1 |
| 2 | U switches to English from the header | S navigates to `/en`, sets `dir="ltr"` and persists the choice locally. The Stage moves to the inline-start (left) side. | FR-00.1 |
| 3 | U drags a photo over the window | S: iris → `armed` (aperture 0.55); the Stage shows the drop target "Drop to look". | FR-00.3 |
| 4 | U drops the file while signed out | S holds the file in memory and opens `/en/sign-in?next=resume-upload` with the notice "Sign in to keep this image in your history. Nothing has been uploaded yet." | FR-00.9, A1 |
| 5 | U chooses "Create account" and submits the sign-up form | S registers, sets cookies and returns to `/en`, then uploads the held file automatically. | FR-06.1 |
| 6 | Upload completes | S: iris → `ingest` (snaps to 1.0); the image focus-pulls onto the Stage inside viewfinder brackets; the MetaStrip shows `4032×3024 · 2.1 MB · JPEG · LANDSCAPE`; the URL becomes `/en/s/{id}`. | FR-00.6 |
| 7 | U presses "Describe" | S: iris → `analysing` (detent rotation); status reads "Looking at the image…". | FR-01.1 |
| 8 | Result arrives | S: iris → `resolved`, then recedes into the header. Plate `PL. 001` focus-pulls in: title, reading, annotations ① to ④ with ink leader lines to their regions, and the stamp `OLLAMA · qwen2.5vl:7b · LIVE · 6.4 s`. | FR-01.1, 01.3, 01.4 |
| 9 | U hovers annotation ② | S highlights region ② on the Stage (Lumen stroke) and dims the others. | FR-01.3 |
| 10 | U types "What brand is the bicycle?" and presses Enter | S shows Q1 immediately and a detent indicator. The answer appears with the iris glyph and provenance. | FR-02.1, 02.2, 02.9 |

**A11y:** after step 8, a polite live region announces "Plate 1 ready. Live, model qwen2.5vl 7b. Four findings." Focus stays on the Describe button; it does not jump.

---

## J2. Arabic document capture on mobile (OCR + document fields)

**Persona:** P2 Omar · **Platform:** iOS · **Precondition:** signed in, Arabic UI, `ocr.mode = live`.

| # | Step | Detail | Refs |
|---|---|---|---|
| 1 | U opens the app | The Look screen shows the iris capture button (round) and "Choose from photos" «اختر من الصور». | FR-00.3 |
| 2 | U taps the capture button | Camera opens. Pressing the shutter gives light haptic feedback; the iris goes `armed` → `ingest`. | FR-05.12 |
| 3 | Preview confirm | "Use photo" «استخدم الصورة» / "Retake" «أعد التصوير». | – |
| 4 | U confirms | Upload begins; the Stage pins at the top and the Reading area appears below with the actions «صِف» (Describe), «اقرأ النص» (Read text) and «حلّل المستند» (Read document). | FR-00.6 |
| 5 | U taps «حلّل المستند» | Iris → `analysing`; status «جارٍ تحليل المستند…». | FR-03.6 |
| 6 | Result | Plate «لوحة 001», doc type «فاتورة» (receipt), fields: date `2026-11-21`, amount `148.500 JOD`, phone `+962 7…`, each with a copy action and a confidence value. The amount and phone values are bidi-isolated so they keep LTR order inside the RTL list. | FR-03.6, NFR-I18N-4 |
| 7 | U taps copy on the amount | Value copied; success haptic; inline confirmation «نُسخ» ("Copied") for 2 s, also announced. | FR-03.5 |
| 8 | U exports | Session menu → Export → JSON → iOS share sheet. | FR-04.5 |
| 9 | U deletes | Menu → «حذف الجلسة» → confirmation dialog → session removed, return to History with the notice «حُذفت الجلسة». | FR-04.6 |

---

## J3. Follow-up conversation in Arabic (student)

**Persona:** P1 Layla · **Platform:** Android · **Precondition:** existing session with an OCR plate of a lecture slide.

1. U opens the session from History (search «فارماكولوجي» matches the extracted text). Refs FR-04.3, FR-04.8.
2. U types «اشرحي لي الرسم البياني في الأعلى» ("explain the diagram at the top").
3. S sends with `language: "ar"`. The answer appears in Arabic under «س1» with «مستند إلى لوحة 001» ("Grounded in PL. 001"). FR-02.3.
4. U asks a mixed-script question: «ما هو الـ mechanism هنا؟». The composer keeps the logical order, and the rendered question isolates the Latin run. NFR-I18N-4.
5. U switches "Answer in" to English for one question; the UI stays Arabic. FR-02.4.

---

## J4. Low-vision user with TalkBack and speech output

**Persona:** P3 Huda · **Platform:** Android with TalkBack, font scale at maximum, high-contrast text · **Precondition:** signed in, Arabic.

| # | Step | What TalkBack reads (Arabic UI) | Refs |
|---|---|---|---|
| 1 | Open app | «مساعد الرؤية بالذكاء الاصطناعي. زر، التقاط صورة» ("AI Vision Assistant. Button, capture image") | FR-05.2 |
| 2 | Double-tap capture; camera opens | «الكاميرا جاهزة. زر الالتقاط في الأسفل» ("Camera ready. Capture button at the bottom") | FR-05.1 |
| 3 | Capture, confirm | «جارٍ رفع الصورة» then «استُلمت الصورة» ("Uploading image", then "Image received") | FR-05.8 |
| 4 | Swipe to «اقرأ النص», double-tap | «جارٍ قراءة النص» ("Reading text") | FR-05.8 |
| 5 | Result | «اللوحة 1 جاهزة. نص مستخرج، 6 أسطر. تحذير: بعض الأسطر بثقة منخفضة.» ("Plate 1 ready. Extracted text, 6 lines. Warning: some lines have low confidence.") | FR-03.4, 05.9 |
| 6 | Swipe to "Read aloud" | Button «اقرأ بصوت عالٍ». Because TalkBack is active, nothing auto-plays; the user can read line by line with TalkBack or press this button. | FR-05.7 |
| 7 | Asks «ما تاريخ الانتهاء؟» ("What is the expiry date?") | The answer is announced when it arrives: «إجابة، وضع مباشر، النموذج…: تاريخ الانتهاء…» ("Answer, live mode, model…: the expiry date is…") | FR-02.2, 05.9 |
| 8 | Medicine-label caution | When the image appears to be a medicine label (tag `medication` from the VLM), the plate includes: «تحقّق من الجرعة مع الصيدلي. هذا التطبيق ليس أداة طبية.» ("Check the dosage with a pharmacist. This app is not a medical tool.") | PRODUCT_VISION §6 |

**Layout at maximum scale:** the Stage collapses to a 96 dp thumbnail bar and the Reading takes the full height. Nothing is truncated; long labels wrap.

---

## J5. Managing history and deleting the account

**Persona:** P4 Nadia · **Platform:** web · **Precondition:** 40 sessions.

1. `/en/history` shows the pinned section, then the index. U filters by tag `archive-1948`. FR-04.4.
2. U opens a session, exports `md` for one analysis using its `analysis_id`. FR-04.5.
3. U goes to `/en/settings` → Privacy, reads what is stored and which providers are configured. FR-06.9.
4. U selects "Delete account". A dialog explains: "This permanently deletes your account, 40 sessions and all their images. This can't be undone. Copies in encrypted backups expire within {backup_window}." U types their e-mail address to enable "Delete account". FR-06.6.
5. S calls `DELETE /me` → 204, clears cookies and redirects to `/en` with the notice "Your account and data were deleted."

---

## Failure paths

### F1. No vision model configured (`vision.mode = basic`)

1. On load, `/capabilities` returns `vision: { provider: "basic", mode: "basic", note: "No vision model configured" }`.
2. The Describe button stays enabled but is labelled "Measure image" / «قِس الصورة», with secondary text "No vision model is configured".
3. The result is plate `PL. 001` "Measured image report" / «تقرير قياسات الصورة» with a **BASIC** stamp; measurements, dominant colours and quality are shown; there are no annotations; there is no iris glyph.
4. Copy (Notice, info): EN "No vision model is configured, so this is a measured image report, not an AI description." · AR «لا يوجد نموذج رؤية مُهيّأ، لذا هذا تقرير قياسات للصورة وليس وصفًا بالذكاء الاصطناعي.»
5. Questions still work. The answer is stamped BASIC and says it cannot see the image; it may quote extracted text if an OCR plate exists.
6. **A11y:** the plate's accessible name begins "Basic mode, no vision model".

If `vision.mode = unavailable` (not even basic): Describe is disabled and shows the provider `note`; OCR remains usable if configured.

### F2. Low-light image

1. Describe or OCR completes with `quality.low_light: true` (and possibly `blurry`).
2. A warning Notice appears at the top of the plate: EN "This image is quite dark, so results may be less accurate. Retake it with more light if you can." · AR «الصورة معتمة نسبيًا، وقد تكون النتائج أقل دقة. أعد التصوير بإضاءة أفضل إن أمكن.»
3. Mobile: a "Retake" action opens the camera and creates a **new session** (the original is kept until the user deletes it).
4. The plate content is still shown. The warning never replaces the result.

### F3. OCR low confidence

1. OCR returns blocks; three have `confidence < 0.60` and `ocr_mean_confidence = 0.52`.
2. Plate-level Notice: EN "Some text was hard to read (average confidence 52%). Check it against the original." · AR «تعذّرت قراءة بعض النص بوضوح (متوسط الثقة 52%). راجِعه مقابل الأصل.»
3. Each low-confidence block shows a "Low confidence" label and a dashed region outline; activating the block zooms the Stage to its region.
4. Read aloud prefixes low-confidence lines with "Uncertain:" / «غير مؤكد:» when the user has enabled "Announce uncertain lines" (default on when a screen reader is detected on mobile).
5. If zero blocks are returned: "No printed text was found." / «لم يُعثر على نص مطبوع.» with retake guidance.

### F4. Offline

1. The client detects loss of connectivity (`navigator.onLine` / `connectivity_plus`, confirmed by a failed request).
2. A global Notice appears: EN "You're offline. You can still view this screen; new analyses need a connection." · AR «أنت غير متصل بالإنترنت. يمكنك متابعة عرض هذه الشاشة، لكن التحليلات الجديدة تحتاج إلى اتصال.»
3. Actions that need the server are disabled, and their descriptions say why.
4. A capture taken offline stays in memory with "Upload when online" / «ارفع عند الاتصال»; the user can discard it. No automatic background upload in the MVP.
5. On reconnect, the notice is replaced by "Back online" (announced) and `/capabilities` is refetched.
6. History is not available offline in the MVP. Only screens already loaded in memory remain viewable.

### F5. File rejected

| Cause | Detected | Copy (EN / AR) |
|---|---|---|
| Too large | Client (FR-00.5), or server 413 | "This file is larger than {max} MB. Choose a smaller file." / «حجم هذا الملف أكبر من {max} ميغابايت. اختر ملفًا أصغر.» |
| Type | Client by MIME; server 415 by magic bytes | "This file type isn't supported. Use JPEG, PNG, WebP or PDF." / «نوع الملف غير مدعوم. استخدم JPEG أو PNG أو WebP أو PDF.» |
| Undecodable / too many pixels | Server 422 `invalid_image` | "We couldn't open this image. It may be damaged or too large in pixels." / «تعذّر فتح هذه الصورة. قد تكون تالفة أو أبعادها كبيرة جدًا.» |

Iris → `error` (aperture 0.35, single tremor), then back to `idle` after the user dismisses or picks another file.

### F6. Provider timeout or error

1. `POST /analyses` returns 504 `provider_timeout` or 502 `provider_error`. The image and session are already saved.
2. A failed plate is rendered with: EN "The model took too long to respond. Your image is saved. Try again." · AR «استغرق النموذج وقتًا أطول من المتوقع. صورتك محفوظة، حاول مرة أخرى.»
3. "Try again" creates a new analysis. The failed plate remains in the record, collapsed.

### F7. Rate limited

The API returns 429 with `Retry-After`. EN "You've reached the hourly limit for analyses. Try again in {minutes} minutes." · AR «بلغت الحد المسموح به من التحليلات لهذه الساعة. حاول مجددًا بعد {minutes} دقيقة.» (Arabic plural forms come from ICU; this sample shows the `many`/`other` form.) The action button is disabled with a countdown that updates no more than once a minute.

### F8. Demo deployment

When `AVA_DEMO_MODE=true`, plates and answers carry **DEMO** stamps and a persistent banner: EN "Demo data. Results are illustrative and not derived from your image." · AR «بيانات توضيحية. النتائج للعرض فقط وليست مستخرجة من صورتك.» Demo is never combined with live results in one session.

### F9. Session expired

A refresh fails (revoked or expired) → the user lands on sign-in with "Please sign in again. Your sessions are safe." / «يُرجى تسجيل الدخول مرة أخرى. جلساتك محفوظة.» After sign-in they return to the original route. Unsent composer text is kept in memory.

## Assumptions

- A1. Signed-out users can open the workspace and select a file, but the upload waits for sign-in (API v1 has no anonymous sessions). A guest mode is a founder decision.
- A2. The medicine-label caution in J4 depends on the VLM producing a recognisable tag. With no reliable signal, the caution is shown on every OCR/describe plate in a low-emphasis footer instead. To be decided during MVP hardening.
- A3. "Retake" creates a new session rather than replacing the image, because the API has no image-replace endpoint.
- A4. `{backup_window}` is pending a founder decision (Data Retention Policy §5).
