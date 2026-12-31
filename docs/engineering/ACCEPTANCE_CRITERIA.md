# Acceptance Criteria

> Status: **Draft v1.0**. These are Given/When/Then criteria for the MVP **M** requirements in [`../product/PRODUCT_REQUIREMENTS_DOCUMENT.md`](../product/PRODUCT_REQUIREMENTS_DOCUMENT.md), plus the design quality gate (§10). A requirement is accepted only when its criteria pass on web **and** the target mobile platform (Android first; MVP_SCOPE A2), in both `ar` and `en`, unless a criterion names one platform. Test layers follow [`TESTING_STRATEGY.md`](./TESTING_STRATEGY.md).

## 1. Conventions

- IDs: `AC-<module>.<n>`. The **Covers** line lists PRD IDs.
- **Evidence** names the expected test layer: `API` (API integration), `AI` (engine tests), `E2E` (Playwright), `W` (Flutter widget), `X` (cross-stack integration), `M` (manual checklist).
- Copy referenced as "§11 copy" means UX_SPECIFICATION §11.
- Fixtures: `fx-photo` (JPEG with GPS EXIF), `fx-ar-doc` (Arabic printed receipt), `fx-mixed` (Arabic and English page), `fx-dark` (low-light photo), `fx-bomb` (pixel bomb), `fx-poly` (HTML disguised as `.jpg`), `fx-pdf12` (12-page PDF), `fx-blank` (no text).

## 2. Foundation (Module 00)

**AC-00.1 Arabic default and direction.** Covers FR-00.1, NFR-I18N-2. Evidence: E2E, W.
- Given a new visitor with no stored preference, when they open `/`, then they are redirected to `/ar`, `<html>` has `lang="ar" dir="rtl"`, and the Stage sits on the right side of the Reading at ≥ 1080 px.
- Given the Arabic UI, when the user selects English, then the route becomes `/en/…` with `dir="ltr"`, the choice persists across reload, and when signed in `PATCH /me {locale:"en"}` is sent.
- Given RTL, then images, iris rotation direction and the scan line direction are not mirrored.

**AC-00.2 Capabilities drive the UI.** Covers FR-00.2, FR-03.9. Evidence: E2E (mocked), W.
- Given `/capabilities` returns `ocr.mode = "unavailable"` with a `note`, when the Session screen renders, then "Read text" and "Read document" are disabled (`aria-disabled`), remain focusable, and expose the `note` as their description.
- Given `vision.mode = "basic"`, then the header shows the `BASIC` micro-label and Describe is labelled "Measure image" / «قِس الصورة».

**AC-00.3 Intake methods.** Covers FR-00.3. Evidence: E2E, W, M.
- Given the web workspace, when a JPEG is dropped anywhere on the window, or pasted with `Ctrl/Cmd+V`, or chosen via "Choose image", then exactly one `POST /sessions` is sent.
- Given a text (non-file) drag, then the iris does not enter `armed`.
- Given Android, when the user captures a photo and taps "Use photo", then the upload starts. Given they tap "Retake" instead, no upload happens.

**AC-00.4 Client pre-validation.** Covers FR-00.5. Evidence: E2E, W.
- Given `max_upload_bytes = 15 MiB`, when a 20 MiB file is chosen, then no request is sent and the `file_too_large` §11 copy appears with `{max}` = 15.
- Given a `.gif`, then the `unsupported_media_type` copy appears without a request.

**AC-00.5 Server validation and stripping.** Covers FR-00.6, NFR-PRIV-1, NFR-SEC-3. Evidence: API, X.
- Given `fx-poly`, when uploaded, then the response is 415 `unsupported_media_type`.
- Given `fx-bomb`, then the response is 422 `invalid_image`, and peak memory stays below the configured ceiling.
- Given `fx-pdf12`, then `page_count = 12` and processing covers 10 pages (see AC-03.6).
- Given `fx-photo`, when uploaded, then `exif_stripped = true`, the stored preview bytes contain no EXIF/GPS segments, and the preview's longest edge is ≤ 2048 px.

**AC-00.6 Failed upload keeps the file.** Covers FR-00.9. Evidence: E2E, W.
- Given the network fails during upload, then the error copy is shown with "Try again". When the user retries, the same file is uploaded without re-selection.

**AC-00.7 Error mapping.** Covers FR-00.10. Evidence: E2E (mocked), W.
- Given any `ErrorBody.code` in API §4, then the matching §11 copy is shown in the current locale, and "Details" reveals the `request_id`.
- Given `internal_error`, then the generic copy is shown even if `message` is present.

**AC-00.8 Themes and OS preferences.** Covers FR-00.11, FR-00.12, FR-05.5, FR-05.6. Evidence: E2E, W.
- Given the OS is in dark mode with "Match system", then Obsidian applies. Given `prefers-contrast: more`, then the HC palette applies.
- Given `prefers-reduced-motion: reduce`, then no infinite animation is running and no transition exceeds 120 ms.

**AC-00.9 Service unavailable.** Covers FR-00.13. Evidence: E2E (mocked).
- Given `/health` reports `database: "unavailable"`, then a global notice appears and upload and analysis actions are disabled with that reason.

## 3. Image Understanding (Module 01)

**AC-01.1 Describe plate (live).** Covers FR-01.1, FR-01.4. Evidence: E2E (mocked live), W.
- Given a session and a live vision provider, when the user activates Describe, then the iris enters `analysing`, and on 201 a plate `PL. 00n` renders with title, reading, numbered findings, tags and a ProvenanceStamp showing provider, model, `LIVE` and duration.

**AC-01.2 Measurements always real.** Covers FR-01.2. Evidence: X, E2E.
- Given any completed analysis in any mode, then the MetaStrip and the Measurements section display values equal to `result.measurements` and `ImageAsset`.

**AC-01.3 Regions only from boxes.** Covers FR-01.3. Evidence: E2E, W, plus a unit test on the overlay component.
- Given objects A (`box` present) and B (`box: null`), when the plate renders, then exactly one region is drawn (A), both are numbered in the list, and hovering, focusing or tapping A's annotation highlights region A and vice versa.
- Given no object has a box, then the RegionOverlay renders zero shapes.

**AC-01.4 Basic mode honesty.** Covers FR-01.4, FR-01.5, FR-05.9. Evidence: X, E2E, W.
- Given `vision.mode = "basic"`, when Describe runs, then the plate title is "Measured image report" / «تقرير قياسات الصورة», the stamp reads BASIC, the info Notice uses the basic-mode copy, no iris glyph is shown, `objects` is empty, and the plate's accessible name begins with "Basic mode".

**AC-01.5 Demo isolation.** Covers FR-01.4. Evidence: API, E2E.
- Given `AVA_DEMO_MODE` is unset, then no response anywhere has `mode: "demo"`.
- Given it is true, then every plate and answer carries DEMO, the global demo banner is shown, and no session mixes demo with live or basic results.

**AC-01.6 Quality warnings.** Covers FR-01.6, FR-01.7. Evidence: X (`fx-dark`), E2E.
- Given `quality.low_light = true`, then a warning Notice with the low-light copy appears above the findings, the result content is still shown, and on mobile a "Retake" action is offered.
- Given `warnings[]` is non-empty, then each warning is shown verbatim.

**AC-01.7 Multiple plates.** Covers FR-01.8. Evidence: E2E.
- Given a session with two analyses, when a third completes, then it is numbered `PL. 003`, it is expanded, earlier plates collapse to their header, and regions shown belong to the expanded plate only.

**AC-01.8 Confidence display.** Covers FR-01.9. Evidence: W, E2E.
- Given `confidence: 0.873`, then it is shown as `87%` with Western digits in both locales.
- Given `confidence: null`, then no confidence text or placeholder is rendered.

**AC-01.9 Failed analysis.** Covers FR-01.11, NFR-REL-2. Evidence: API, E2E.
- Given the provider times out, then the API returns 504 `provider_timeout`, the failed plate shows the §11 copy with "Try again", and retry creates a new analysis while the failed one remains collapsed.

**AC-01.10 PDF first page.** Covers FR-01.13. Evidence: E2E.
- Given a PDF session, then the Stage shows page 1 and the MetaStrip shows `PDF · {n} PAGES`.

## 4. Visual Conversation (Module 02)

**AC-02.1 Ask and answer.** Covers FR-02.1, FR-02.2, FR-02.9. Evidence: E2E, W.
- Given a session, when the user submits a question of 1–2000 characters, then the question appears immediately as `Q{n}` / «س{n}» in display serif, the composer is disabled with a detent indicator, and on 201 the answer renders with the iris glyph and a ProvenanceStamp.
- Given 2001 characters, then Send is disabled and the over-limit text is shown.
- Given an Arabic IME composition in progress, when Enter is pressed, then nothing is sent.

**AC-02.2 Grounding note.** Covers FR-02.3. Evidence: E2E.
- Given an analysis existed when the question was asked, then the answer shows "Grounded in PL. 00n" / «مستند إلى لوحة 00n», referencing the latest completed plate at that time.

**AC-02.3 Answer language.** Covers FR-02.4. Evidence: E2E.
- Given the Arabic UI with "Answer in: English" selected, then the request carries `language: "en"`, the answer block has `lang="en"`, and the UI stays Arabic.

**AC-02.4 Basic-mode answers.** Covers FR-02.5. Evidence: X, E2E.
- Given `vision.mode ≠ live`, when a question is asked, then the answer has `mode: "basic"`, it states that no vision model is configured, the UI shows BASIC without the iris glyph, and the accessible name begins "Answer, basic mode".

**AC-02.5 Failure keeps the question.** Covers FR-02.6, NFR-REL-1. Evidence: API, E2E.
- Given the provider fails, then the API stores the user message and a failed assistant message, the thread shows both, and "Try again" posts the same content as a new message. The composer text is never cleared by a failure.

**AC-02.6 Copy and read aloud.** Covers FR-02.8. Evidence: E2E, W, M.
- Given an answer, when "Copy" is activated, then the clipboard holds exactly the answer text and "Copied" is shown and announced.
- Given "Read aloud", see AC-05.7.

## 5. OCR & Document Intelligence (Module 03)

**AC-03.1 Extract text in order.** Covers FR-03.1. Evidence: AI, X (`fx-ar-doc`), E2E.
- Given `fx-ar-doc`, when Read text runs, then `text_blocks` are listed in `line_index` order, `full_text` matches the expected reference within the agreed CER threshold for the fixture, and the "paragraph / lines" toggle switches views.

**AC-03.2 Per-block direction.** Covers FR-03.2, NFR-I18N-4. Evidence: E2E, W.
- Given `fx-mixed` in the English UI, then Arabic blocks render RTL (`dir="rtl"`, `lang="ar"`), English blocks render LTR, and `mixed` blocks use `dir="auto"` with no `lang` override.

**AC-03.3 Low confidence.** Covers FR-03.4. Evidence: E2E, W.
- Given blocks with confidence 0.42 and 0.91, then only the 0.42 block shows the "Low confidence" / «ثقة منخفضة» text label and a dashed marker, and the label is present in its accessible name.
- Given `ocr_mean_confidence = 0.52`, then the plate-level notice shows "52%".

**AC-03.4 Copy text.** Covers FR-03.5. Evidence: E2E.
- Given an OCR plate, when "Copy all" is activated, then the clipboard holds `full_text` exactly, in logical order.
- Given a single block's copy action, then only that block's text is copied.

**AC-03.5 Document fields.** Covers FR-03.6. Evidence: AI, X, E2E.
- Given `fx-ar-doc`, when Read document runs, then `doc_type` and fields are shown with key, value, kind and confidence. Amount and phone values are bidi-isolated (`<bdi dir="ltr">`) and display in correct order inside the RTL list. Each value's copy action copies the value only.

**AC-03.6 PDF truncation notice.** Covers FR-03.7. Evidence: API, E2E.
- Given `fx-pdf12`, then results cover pages 1–10 and the plate shows "Only the first 10 pages were read" / «قُرئت أول 10 صفحات فقط».

**AC-03.7 No text found.** Covers FR-03.11. Evidence: X (`fx-blank`), E2E.
- Given `fx-blank`, then the plate shows "No printed text was found." / «لم يُعثر على نص مطبوع.» with retake guidance, and no handwriting claim appears anywhere.

**AC-03.8 Read aloud text.** Covers FR-03.10. Evidence: M, W.
- Given an Arabic voice is available, when Read aloud is activated on `fx-mixed`, then blocks are spoken in order, with a voice switch per block language where a matching voice exists.

## 6. Visual History (Module 04)

**AC-04.1 List and order.** Covers FR-04.1, FR-04.2. Evidence: API, E2E.
- Given 25 sessions, 2 of them pinned, then "Pinned" lists the 2, "All sessions" lists the rest by `updated_at` descending, 20 rows load first, and "Show more" loads the next page using `next_cursor`. Counts use correct Arabic plural forms.

**AC-04.2 Search.** Covers FR-04.3. Evidence: API, E2E.
- Given a session whose OCR text contains «فارماكولوجي», when the user types that term, then after a 300 ms debounce the session appears and "{count} sessions found" is announced.
- Given no match, then the empty-search copy appears with "Clear search".

**AC-04.3 Filters.** Covers FR-04.4. Evidence: E2E.
- Given the filter "Pinned" and tag `archive-1948`, then only matching sessions appear, and the URL carries `pinned` and `tag`.

**AC-04.4 Export.** Covers FR-04.5. Evidence: API, E2E, M (mobile share sheet).
- Given a session, when the user exports `json`, then the file downloads with `Content-Disposition: attachment` and the JSON validates against the `Analysis` schema.
- Given `md` with `analysis_id`, then only that analysis is included, with its provenance.

**AC-04.5 Delete session.** Covers FR-04.6, NFR-PRIV-4. Evidence: API, E2E.
- Given the delete dialog, then initial focus is on "Keep" and the body states permanence.
- When the user confirms, then `DELETE /sessions/{id}` returns 204, the DB rows for the session, its analyses and messages are gone, the storage path holds no files, the user returns to History with "Session deleted" announced, and focus moves to the next row.

**AC-04.6 Rename, pin, tags.** Covers FR-04.7. Evidence: API, E2E.
- Given an eleventh tag or a 33-character tag, then the UI prevents it with an inline message, and the API rejects it with 422 if bypassed.
- Given a title containing U+202E, then it is stored without the control character.

**AC-04.7 Deep link.** Covers FR-04.8. Evidence: E2E.
- Given `/ar/s/{id}` for an owned session, then the Stage, all plates and the thread restore.
- Given another user's session ID, then the not-found view renders (API 404), with no indication that the session exists.

## 7. Accessibility (Module 05)

**AC-05.1 Structure.** Covers FR-05.1. Evidence: E2E (axe), W, M.
- Given each route in each locale and theme, then axe reports zero critical or serious violations, there is exactly one `h1`, plates are `article`s with `h2`, and the skip link is the first focusable element.

**AC-05.2 Names and languages.** Covers FR-05.2. Evidence: E2E, W, M.
- Given any interactive element, then it has a non-empty accessible name in the UI language.
- Given the language switch, then its label is in its target language with matching `lang`.

**AC-05.3 Keyboard.** Covers FR-05.3, FR-05.13. Evidence: E2E, M.
- Given keyboard only, then journey J1 (upload via "Choose image", describe, ask, copy, delete) completes, focus is always visible (≥ 2 px, ≥ 3:1), and focus is never obscured by sticky regions.
- Given shortcuts are disabled in Settings, then `D`, `T`, `F` and the other single-key shortcuts do nothing.
- Given focus in the composer, then typing "d" types the character.

**AC-05.4 Text scaling and reflow.** Covers FR-05.4. Evidence: E2E (320 px viewport, 200% zoom), W (text scale 2.0), M (iOS AX5).
- Given 320 CSS px width, then there is no horizontal page scroll and all actions are reachable.
- Given Flutter text scale 2.0, then no overflow errors occur and the Stage starts collapsed.

**AC-05.5 Reduced motion.** Covers FR-05.6. Evidence: E2E, W.
- Given reduced motion, then the iris renders as a static glyph with a text status, and Exploded View (if present) is a flat toggle.

**AC-05.6 Announcements.** Covers FR-05.8, FR-05.9. Evidence: E2E (live-region assertions), M.
- Given an analysis completes, then exactly one polite announcement occurs, including the plate number and mode, and focus does not move.

**AC-05.7 Speech output.** Covers FR-05.7. Evidence: W, M.
- Given no Arabic voice is available, then "Read aloud" on Arabic content is disabled with the no-voice message.
- Given only a remote web voice, then the disclosure dialog appears before first use.
- Given TalkBack or VoiceOver is active, then nothing auto-plays.

**AC-05.8 Image alternative.** Covers FR-05.10. Evidence: E2E, W.
- Given a session with a plate, then the Stage image's accessible description equals the latest plate's reading, and every region has a list equivalent.

**AC-05.9 Targets and gestures.** Covers FR-05.11, FR-05.14. Evidence: W (tap-target guidelines), M.
- Given any mobile screen, then all targets are ≥ 48 dp (Android) or 44 pt (iOS).
- Given a screen reader is active, then zoom and pan are operable via buttons.

## 8. Account & Privacy (Module 06)

**AC-06.1 Register and sign in.** Covers FR-06.1, FR-06.2, NFR-SEC-1. Evidence: API, E2E.
- Given a valid e-mail and a password of 10–128 characters, when registering on web, then the response is 201 with cookies set and `refresh_token: null` in the body.
- Given a 9-character password, then the response is 422 with a field message.
- Given wrong credentials, then the generic incorrect-credentials copy is shown.

**AC-06.2 Refresh and expiry.** Covers FR-06.3, NFR-SEC-1. Evidence: API, E2E, W.
- Given an expired access token, then the client refreshes once and retries transparently.
- Given a reused rotated refresh token, then the whole family is revoked and the user lands on sign-in with `next` preserved and composer text kept.

**AC-06.3 Transport rules.** Covers FR-06.4. Evidence: API, M.
- Given cookie auth, when a state-changing request omits `X-AVA-CSRF`, then the response is 403.
- Given mobile, then the refresh token exists only in secure storage and never in logs.

**AC-06.4 Delete account.** Covers FR-06.6. Evidence: API, E2E.
- Given the delete-account dialog, then "Delete account" is disabled until the typed e-mail matches (case-insensitive, trimmed).
- When the user confirms, then `DELETE /me` returns 204, all sessions, analyses, messages and files are gone, all refresh families are revoked, and the user lands on `/[locale]` with the confirmation notice.

**AC-06.5 Privacy summary.** Covers FR-06.9, NFR-PRIV-5. Evidence: E2E.
- Given Settings → Privacy, then it lists the configured providers from `/capabilities`, states EXIF/GPS stripping and no-training, and discloses any off-infrastructure provider.

**AC-06.6 No content in telemetry or logs.** Covers FR-06.10, NFR-PRIV-3. Evidence: API (log capture), M.
- Given a full test run, when the captured logs are searched for fixture text, questions, tokens and e-mails, then there are no matches outside the permitted auth audit fields.

## 9. Cross-cutting honesty and non-functional checks

| ID | Given / When / Then | Evidence |
|---|---|---|
| AC-X.1 | Given any provider in `basic`, `demo` or `unavailable`, when any response is produced, then `mode` is never `live` | AI, API |
| AC-X.2 | Given any analysis result without a `box`, then no UI on any platform draws a shape for it | E2E, W |
| AC-X.3 | Given the default configuration with no credentials, when the stack starts, then all MVP features work in `basic` mode with real OCR and no outbound calls to paid services | X, M |
| AC-X.4 | Given the reference environments, then NFR-PERF-1/2/4 measurements are recorded, and any misses are signed off | M |
| AC-X.5 | Given the token build, then all `contrastPairs` pass in all four palettes | CI |

## 10. Design quality gate

Each MVP screen (Workspace, Camera/Confirm, Session, History, Settings, Sign in, Sign up, dialogs, Not found) is reviewed in `ar` and `en`, Obsidian and Paper, at compact and expanded widths. **All ten criteria must pass.** Design signs off, with screenshots attached to the release ticket.

| # | Criterion | Pass when |
|---|---|---|
| 1 | **Hierarchy** | Each screen has exactly one hero moment (iris, plate or index). The `h1` and primary action are identifiable within 3 seconds in a 5-person hallway test. One primary button per region |
| 2 | **Typography** | Only the scale tokens are used. Display serif only for the human or editorial voice; answers in text sans. No letter-spacing or case transform on Arabic. Arabic size and line-height adjustments are applied. Reading measure ≤ 75 (Latin) / 65 (Arabic) characters |
| 3 | **Composition** | Stage/Reading asymmetry (≈7/5 at expanded). Metadata lives in the margin column. No rounded card grids, chat bubbles, gradients (except the iris rim and stage vignette) or glassmorphism |
| 4 | **Spacing** | All spacing values are `space.*` tokens. Vertical rhythm is consistent between plates (`space.6`) and plate sections (`space.5`). No ad-hoc pixel values in code review |
| 5 | **Alignment** | All alignment is logical (start/end). The mirrored layout in `ar` is checked side by side with `en`, and nothing optical (image, iris, scan) is mirrored. Text baselines align across Stage and Reading headers |
| 6 | **Contrast** | Only token colour pairs. Interactive boundaries use `lineStrong`. Lumen is never used for text. Region overlays are visible on light, dark and busy photo fixtures |
| 7 | **Interaction** | Every state in the UX spec (loading, empty, error, success, plus extras) is implemented and reviewed. Hover, press, focus and disabled match Design System §6.10. No fake skeletons. Feedback timing matches Interaction §8 |
| 8 | **Responsiveness** | Correct at 320, 390, 720, 1080 and 1440 px. Mobile is correct at text scale 1.0 and 2.0. No horizontal scroll. The Stage collapses as specified |
| 9 | **Accessibility** | AC-05.x pass for the screen, and the ACCESSIBILITY_STANDARD §11 manual items for the screen are executed |
| 10 | **Brand consistency** | Colour semantics are respected (Ion for human action only, Lumen for perception, Iris violet for machine voice). Provenance is visible on every machine output. Copy follows the brand voice (plain verbs, no "magic", no hype). No emoji or AI-sparkle icons |

## 11. Definition of done (per requirement)

1. The acceptance criteria above pass, with evidence linked.
2. Strings exist in `ar` and `en` and have been reviewed.
3. No new hard-coded design values.
4. Tests are added at the layer named in the Evidence column.
5. Docs are updated if behaviour differs from a spec (spec and implementation change in the same PR).

## 12. Assumptions

- A1. CER thresholds per OCR fixture are set when the fixtures are created, based on the Tesseract baseline measured in AI_MODEL_EVALUATION §10.
- A2. Mobile E2E on devices is manual until device CI exists (TESTING_STRATEGY §3).
- A3. The "3 seconds, 5 people" hierarchy check is a lightweight heuristic, not a formal study.
