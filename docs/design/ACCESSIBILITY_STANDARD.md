# Accessibility Standard

> Status: **Draft v1.0**. This is the release-gating standard for web and mobile. Requirements: PRD FR-05 and NFR-A11Y. Nothing here asserts current conformance. Conformance is claimed only after the §11 checklist passes and is recorded.

## 1. Target

- **WCAG 2.2 Level AA** for the web app, in both `ar` and `en`, in all four themes (Obsidian, Paper and their high-contrast variants).
- **Mobile:** the same success criteria applied through platform semantics (WCAG2ICT interpretation), plus platform guidance (Apple HIG Accessibility, Android Accessibility).
- **Primary assistive-technology scenarios:** Arabic TalkBack (P3), Arabic and English VoiceOver, NVDA with Firefox and Chrome, keyboard only, 200% text, high contrast, reduced motion.
- Accessibility is built in for everyone. The product is general-purpose, so no "accessible mode" fork exists: one UI serves all.

### WCAG 2.2 additions we design for explicitly

| SC | Level | How we meet it |
|---|---|---|
| 2.4.11 Focus Not Obscured (Minimum) | AA | `scroll-padding` for the sticky header, pinned Stage and composer (Interaction §4) |
| 2.5.7 Dragging Movements | AA | Drag-and-drop upload has "Choose image"/"Paste". Stage pan has zoom and "Fit" buttons |
| 2.5.8 Target Size (Minimum) | AA | ≥ 24×24 CSS px everywhere, 44×44 for primary actions (FR-05.11) |
| 3.2.6 Consistent Help | A | "Help & privacy" lives in the same place (account menu / Settings) on every screen |
| 3.3.7 Redundant Entry | A | Sign-up → sign-in never asks for the same data twice; composer text survives re-auth |
| 3.3.8 Accessible Authentication (Minimum) | AA | E-mail and password with paste and password-manager autofill allowed; no CAPTCHA or cognitive tests. A future anti-abuse mechanism must keep a non-cognitive alternative |

## 2. Responsibilities

| Role | Owns |
|---|---|
| Design | Contrast in tokens, focus styles, target sizes, motion alternatives, copy for announcements |
| Engineering (web) | Semantic HTML, ARIA only where HTML is insufficient, live regions, `lang`/`dir`, keyboard |
| Engineering (mobile) | `Semantics` tree, `MergeSemantics`/`ExcludeSemantics`, `SemanticsService.announce`, locale attributes, `textScaler` |
| QA | §11 checklist per release, AT matrix |
| Content | Arabic and English strings, ICU plurals, screen-reader phrasing review by native speakers |

## 3. Semantic structure

### Web

- One `<h1>` per route (see Information Architecture §7). Landmarks: `header` (banner), `nav`, `main`, and `footer` if present. The Stage is `<section aria-label="Image">` / «الصورة». The Reading is `<section aria-label="Reading">` / «القراءة».
- **Skip link** to `main` as the first focusable element.
- **Plates:** `<article aria-labelledby>` with an `h2`. Sections within use `h3` (Reading, Findings, Measurements).
- **Findings and lines:** `<ol>`. Fields: `<dl>`. MetaStrip: `<dl>`.
- **Interview thread:** `<section>` with heading "Questions", each exchange an `<article>`.
- **Stage image:** `<img alt="">` is **not** used. The image has an accessible name ("Session image: {title}"), and `aria-describedby` points to the latest plate's reading (FR-05.10). Until a plate exists, the description is the MetaStrip summary.
- **Status messages:** one page-level `aria-live="polite"` region for progress and results, and `role="alert"` only for user-initiated failures. Messages are de-duplicated: the same text is not re-announced within 2 s.
- Use native elements (`button`, `a`, `input`, `dialog`, `details`). Custom widgets follow WAI-ARIA APG patterns (radio group, menu button, disclosure, dialog).

### Flutter

- `Semantics(header: true)` for headings. `MergeSemantics` for rows (thumbnail + title + meta become one node). `ExcludeSemantics` for decorative brackets and the hero iris animation.
- Announcements via `SemanticsService.announce(message, textDirection)` with the correct `TextDirection`.
- Custom actions (`CustomSemanticsAction`) for row and annotation menus (Copy, Read aloud, Delete).
- Traversal order follows reading order. Use `OrdinalSortKey` only where the visual layout is non-linear (pinned Stage plus scrolling Reading).

## 4. Screen readers: support realities and limitations

Arabic support is generally available but uneven. The product must work with what users actually have and must never assume a high-quality Arabic voice exists.

| Screen reader | Platform | Arabic reality | Our obligations |
|---|---|---|---|
| **VoiceOver** | iOS, iPadOS, macOS | Built-in Arabic voices and Arabic braille. Switches voice from language attributes when content is tagged. Mixed-language strings in one node are often read with a single voice | Tag content language per node/element. Keep Latin model names in separate nodes from Arabic prose where possible |
| **TalkBack** | Android | Speech depends on the installed TTS engine (e.g. Google Speech Services or a manufacturer engine such as Samsung TTS); Arabic voice data may need downloading. Per-span language switching depends on the engine and on the app passing locale spans | Pass locale attributes (`LocaleStringAttribute` / attributed labels) where the Flutter version supports them; verify on device. Never rely on voice switching for meaning |
| **NVDA** | Windows (free) | Default eSpeak NG supports Arabic but is synthetic and weak on undiacritised text (common in OCR). Windows OneCore Arabic voices are usable if the Arabic speech pack is installed. "Automatic language switching" relies on `lang` attributes and must be enabled by the user | Correct `lang` on `<html>` and on every content block whose language differs. Test with both eSpeak NG and OneCore |
| **Narrator** | Windows | Arabic voices available with language packs | Best-effort test before v1.0 |
| **JAWS** | Windows (commercial) | Arabic supported with additional voices | Not in the free-first test matrix; best effort, community-reported issues triaged |
| **Orca** | Linux | Arabic via speech-dispatcher / eSpeak NG | Best effort |

**Known Arabic-specific issues and mitigations:**

1. **Undiacritised text is ambiguous** (homographs). Synthesisers may mispronounce OCR output. We cannot fix this in the voice; we expose the text for braille display and character navigation, and keep it exact.
2. **Western digits in Arabic prose** are read correctly by most Arabic voices, but symbols (`×`, `·`, `%`) may be skipped or read in English. Technical metadata therefore gets spoken-form labels ("4032 by 3024 pixels" / «4032 في 3024 بكسل»).
3. **Bidi punctuation:** screen readers read logical order, so visual mirroring errors do not affect speech, but a wrong `dir` can attach punctuation to the wrong run. Every user and model text node uses `dir="auto"` or an explicit direction.
4. **Plurals:** Arabic has six plural categories. All counts in announcements use ICU plurals, never `{n} items` concatenation.
5. **Dialect:** answers are in Modern Standard Arabic (`ar`). Dialect-specific voices are not assumed.

## 5. Language and direction

- `<html lang="ar" dir="rtl">` or `<html lang="en" dir="ltr">` from the route locale.
- Content language tags:
  - Model answers: the request `language`.
  - TextBlocks: their `language` (`ar` / `en`). `mixed`/`null` → no `lang` override, `dir="auto"`.
  - Field values of kind `date`/`amount`/`phone`/`email`/`url`: `dir="ltr"` inside `<bdi>`.
- The language switch is labelled in its target language ("English" in the Arabic UI, «العربية» in the English UI) with `lang` set accordingly, so screen readers pronounce it correctly.

## 6. Visual accessibility

### Contrast

- Text and UI contrast is guaranteed by the token pairs (Design System §2.1). Every declared pair passes in all four palettes.
- `hairline` is decorative (≈1.3:1). Interactive boundaries use `lineStrong` (≥ 3:1).
- Lumen is non-text only.
- **Overlays on photos:** contrast cannot be guaranteed, so regions use the dual stroke, and every region has a list equivalent.
- **Colour is never the only signal:** low confidence has a text label and a dashed outline; BASIC and DEMO are words; errors have icons and text.

### Text scaling

- **Web:** all type in `rem`. Supports 200% browser zoom and text-only zoom without loss. Reflow at 320 CSS px (WCAG 1.4.10): single column, Stage as a thumbnail bar, no horizontal scroll except image pan.
- **Text spacing override (1.4.12):** no clipping when users apply the spacing bookmarklet. Note that letter-spacing on Arabic can break cursive joining in some engines. We do not apply it ourselves; we only ensure containers do not clip.
- **Mobile:**
  - Honour `MediaQuery.textScaler` with no clamping for body and label styles. Platform non-linear scaling (Android 14+) is respected as delivered.
  - Layouts are tested at 200% (Android maximum) and iOS AX5.
  - At ≥ 160%, the Stage starts collapsed and action rows wrap to stacked buttons.
- **Truncation:** titles may truncate to 2 lines in History rows only, with the full title in the accessible name and on the session screen.

### High contrast and forced colours

- `prefers-contrast: more` and iOS Increase Contrast select the HC palettes automatically. A manual override is in Settings.
- **Windows `forced-colors: active`:** borders and focus outlines must remain (use `outline`, not `box-shadow`, for focus). SVG icons and the iris use `currentColor`. Region overlays use `Highlight`. The stamp outline stays visible. `forced-color-adjust: none` is used only on the photo itself.
- **Android:** system high-contrast text may not apply to Flutter-rendered text, so the in-app High contrast setting is the supported path, and we say so in Settings help.

## 7. Speech output ("Read aloud")

### Engines

| Platform | Engine | Notes |
|---|---|---|
| Web | Web Speech API `speechSynthesis` | Voices load asynchronously (`voiceschanged`). Availability depends on browser, OS and installed language packs |
| Android | `flutter_tts` → device TTS engine | Check `isLanguageAvailable("ar")` and the voice list. Voice data may be "not installed" |
| iOS | `flutter_tts` → `AVSpeechSynthesizer` | System Arabic voice(s); enhanced voices may need downloading in system settings |

**Arabic voice availability varies.** Examples that must be verified in the test matrix, not assumed:

- macOS and iOS ship Arabic system voices.
- Edge on Windows exposes Microsoft online voices, including Arabic.
- Chrome on Android uses the device engine.
- Linux browsers depend on speech-dispatcher/eSpeak NG being installed.

### Rules

1. **Detect, don't assume.** Choose a voice whose `lang` matches the content language (`ar*`, `en*`). If none exists, "Read aloud" is shown disabled with the reason "No Arabic voice is available on this device." / «لا يتوفر صوت عربي على هذا الجهاز.» and a help link explaining how to add one in system settings.
2. **Privacy of voices (web).** Prefer voices with `localService: true`. If the only matching voice is remote (`localService: false`), the first use shows: "This voice is provided online by your browser, so the text will be sent to its service. Continue?" / «هذا الصوت يقدّمه متصفحك عبر الإنترنت، لذا سيُرسل النص إلى خدمته. هل تريد المتابعة؟» The choice is remembered per voice.
3. **Do not auto-play over a screen reader.** On mobile, `MediaQuery.accessibleNavigation` true → auto-read is off and the setting is hidden. On web, screen-reader presence is not reliably detectable, so auto-read is always off by default and opt-in.
4. **Chunking:** speak per TextBlock or sentence (≤ 200 characters per utterance), switching voice by block language. This avoids engine cut-offs on long utterances.
5. **Controls:** Play/Pause, Stop, rate 0.5×–2× (default 1×), voice picker per language. The currently spoken block is highlighted. Under reduced motion it is highlighted without smooth scroll.
6. **Interruption:** starting a new read stops the previous one. Navigating away stops speech.
7. **Audio session (iOS):** use the playback category with ducking of other audio, so speech plays when the user explicitly asks for it.
8. **No server-side TTS in the MVP.** Any future server TTS goes behind the provider abstraction and is disclosed.

## 8. Motion, time and flashing

- Reduced motion follows the OS (`prefers-reduced-motion`, `MediaQuery.disableAnimations`) and the in-app override. Specification: Motion Guidelines §3–§4.
- No content flashes more than once per second (2.3.1).
- No time limits on reading or answering. Rate-limit waits are server constraints and are explained, not hidden. Session expiry preserves input (FR-06.3).
- Loops (Breath, Detent, Scan) stop under reduced motion and when off-screen. Users can stop any speech at any time.

## 9. Conveying honesty modes accessibly

The honesty contract (API §2) must be as clear to screen-reader, braille and speech users as it is visually.

| Mode | Plate / answer accessible name begins with | Completion announcement | Read aloud prefix |
|---|---|---|---|
| `live` | "Plate 2, Description." then the stamp: "Produced by Ollama, model qwen2.5vl 7b, live." | "Plate 2 ready. Live." | None (optional "Announce source" setting adds the stamp) |
| `basic` | "Plate 2, Measured image report. Basic mode: no vision model configured." / «اللوحة 2، تقرير قياسات الصورة. الوضع الأساسي: لا يوجد نموذج رؤية مُهيّأ.» | "Plate 2 ready. Basic mode, no vision model." | "Basic mode." / «الوضع الأساسي.» |
| `demo` | "Plate 2. Demo data, not from your image." / «اللوحة 2. بيانات توضيحية، ليست من صورتك.» | "Demo result ready. Not from your image." | "Demo data." / «بيانات توضيحية.» |
| `unavailable` | Control disabled with `aria-disabled` and its description set to the provider `note` | – | – |

- The global DEMO banner is a labelled region near the top of `main`, so it is encountered first in the reading order.
- Low confidence is part of the line's name ("Line 3, low confidence: …").
- Findings with a region say "has a region on the image". No region is implied otherwise.
- Answers in `basic` mode do not use the iris glyph, and their accessible name never says "AI answer".

## 10. Keyboard, pointer and input

- Full keyboard operability (2.1.1) with no traps (2.1.2). Shortcuts can be disabled (2.1.4). See Interaction §6.
- Focus visible (2.4.7), with a 2 px ring at ≥ 3:1. Focus order follows meaning (2.4.3).
- **Pointer:** activation on up-event (2.5.2). Labels match accessible names (2.5.3): the visible label text is included at the start of the name. No motion actuation.
- **Gestures:** every multipoint or path gesture has a single-pointer alternative (2.5.1). See Interaction §7.
- **Forms:** labels and instructions (3.3.2), error identification and suggestion (3.3.1, 3.3.3), `autocomplete` tokens (1.3.5).

## 11. Testing checklist

### Automated (every PR, target CI)

- [ ] axe-core (via Playwright) on every web route × {`ar`, `en`} × {Obsidian, Paper, Obsidian HC, Paper HC}: zero critical or serious violations.
- [ ] ESLint `jsx-a11y` rules pass.
- [ ] Token build verifies all `contrastPairs` (fails the build on regression).
- [ ] Flutter widget tests: `meetsGuideline(androidTapTargetGuideline)`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline` on each screen.
- [ ] Reduced-motion test: no infinite animation active, no transition > 120 ms.
- [ ] Honesty tests: `basic`/`demo` fixtures produce the required accessible-name prefixes (§9).

### Manual (each release candidate)

| # | Check | Web | Android | iOS |
|---|---|---|---|---|
| 1 | Complete J1 (describe + question) with keyboard only; focus always visible and never obscured | ● | – | – |
| 2 | Complete J2/J4 with a screen reader in **Arabic**: NVDA (Firefox), TalkBack, VoiceOver | ● | ● | ● |
| 3 | Same in **English** | ● | ● | ● |
| 4 | Reading order matches visual order in RTL and LTR | ● | ● | ● |
| 5 | Every control has a meaningful name in the current language; no "button" or "unlabelled" | ● | ● | ● |
| 6 | Content `lang` switching works where the AT supports it (record which ones do) | ● | ● | ● |
| 7 | Status and result announcements: once each, with mode included | ● | ● | ● |
| 8 | 200% zoom / text size and 320 px reflow: no loss, no overlap, no horizontal scroll | ● | ● | ● |
| 9 | iOS AX5 Dynamic Type: usable; Stage collapsed; nothing truncated except permitted titles | – | – | ● |
| 10 | High contrast: automatic and manual; Windows forced colours | ● | ● | ● |
| 11 | Reduced motion: iris static with text status; no loops | ● | ● | ● |
| 12 | Read aloud in Arabic and English; no-voice state; remote-voice disclosure (web) | ● | ● | ● |
| 13 | Read aloud does not auto-play with a screen reader active | ● | ● | ● |
| 14 | Destructive dialogs: initial focus on the safe action; Esc cancels; focus returns | ● | ● | ● |
| 15 | Touch targets ≥ 44 pt / 48 dp; spacing ≥ 8 dp | – | ● | ● |
| 16 | Low-confidence and BASIC/DEMO understandable without colour (greyscale check) | ● | ● | ● |
| 17 | Text spacing override causes no clipping (Arabic and English) | ● | – | – |
| 18 | Sign-in works with a password manager and paste | ● | ● | ● |

### AT and browser matrix (minimum before Beta exit)

| AT | Platform | Browser / app | Languages |
|---|---|---|---|
| NVDA (latest) with eSpeak NG and OneCore Arabic | Windows 11 | Firefox, Chrome | ar, en |
| VoiceOver | macOS (latest) | Safari | ar, en |
| VoiceOver | iOS (latest two) | App, Safari | ar, en |
| TalkBack (latest) with Google Speech Services Arabic | Android 13+ | App, Chrome | ar, en |
| Keyboard only | Windows / macOS | Chrome, Firefox, Safari | ar, en |

### User testing

At least one moderated session per platform with daily screen-reader users who read Arabic, before v1.0 (Roadmap Phase 2). Findings are logged with WCAG SC references.

## 12. Known limitations (to be stated honestly in Help)

- OCR quality for low-light, angled or handwritten text is limited (Tesseract baseline). The product flags uncertainty but cannot guarantee correct reading.
- Arabic speech quality depends on the device's voices, which are outside our control.
- Region overlays describe only what the model returned. Many vision models return no coordinates, so many findings will have no region.
- The product is not a navigation or safety aid and must not be used for medication dosing or hazard decisions without human verification.

## 13. Assumptions

- A1. Flutter's semantics locale attributes behave as documented on the Flutter version in use. This must be verified on device, and the fallback is a single-language label per node.
- A2. Web cannot detect screen readers, so speech defaults are conservative (off).
- A3. The AT matrix uses free tools (NVDA, VoiceOver, TalkBack) per the free-first policy. JAWS testing is best effort.
