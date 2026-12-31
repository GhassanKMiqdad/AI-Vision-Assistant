# Interaction Guidelines

> Status: **Draft v1.0**. These are target behaviours for pointer, keyboard, touch, haptics and feedback. Visual states: [`DESIGN_SYSTEM_SPECIFICATION.md`](./DESIGN_SYSTEM_SPECIFICATION.md) §6. Motion: [`MOTION_DESIGN_GUIDELINES.md`](./MOTION_DESIGN_GUIDELINES.md). Accessibility: [`ACCESSIBILITY_STANDARD.md`](./ACCESSIBILITY_STANDARD.md).

## 1. Principles

1. **Acknowledge in under 100 ms, explain by 1 s.** Every input gets an immediate visual or haptic response. Anything slower gets words.
2. **Every gesture has a button.** No action is available only by drag, swipe, pinch, long-press, hover or keyboard shortcut.
3. **Never lose user input.** Files, typed questions and form values survive errors, network loss and re-authentication.
4. **Confirm only what cannot be undone.** Reversible actions happen immediately. Irreversible ones get a specific dialog.
5. **Direction-aware, not direction-blind.** UI navigation follows the reading direction. Image-space interaction (pan, regions) follows the image.

## 2. Hover (pointer devices only)

| Element | Hover response | Timing |
|---|---|---|
| Buttons | Overlay +6% `textPrimary` | `instant` |
| HistoryIndex row | Row background `sunken`; overflow button becomes visible (it is always visible to keyboard and touch users) | `instant` |
| Annotation | Row `sunken`; linked region highlighted (M12); leader line draws (M11, expanded+) | `instant` / `base` |
| Region on Stage | Same as hovering its annotation, in reverse; cursor `pointer` | `instant` |
| Tooltip triggers | Tooltip after 500 ms (spec); remains while the pointer is over the trigger or tooltip; Esc dismisses | – |

- Hover is gated with `@media (hover: hover)` so touch devices never get sticky hover.
- Hover never reveals information that is unavailable through focus or tap.

## 3. Press and activation

- **Press state:** overlay +12% at `instant` (M19). No scale-down on buttons (instrument feel).
- **Activation:** on pointer **up** inside the target, so the user can slide off to cancel. The mobile capture button arms on press-down (iris `armed`) and fires on release.
- **Double activation guard:** after activation, async actions enter `busy` (`aria-busy="true"`, detent indicator) and ignore further activation until they settle. Retries are explicit.
- **Primary action per region:** one primary button per region (Stage, plate actions, dialog).

## 4. Focus

- **Visible focus:** `:focus-visible` uses a 2 px `focusRing` outline at 2 px offset. Focus is never removed without a replacement. In high contrast, the ring is `#FFFFFF` (Obsidian HC) or `#000000` (Paper HC).
- **Focus order** follows the DOM and semantics order, which follows the RTL or LTR reading order: header → global notice → Stage tools → Reading (session header → actions → plates → thread → composer).
- **Focus is not stolen:**
  - When an analysis completes, focus stays where it was, and the result is announced (FR-05.8).
  - When a route changes, focus moves to the new page's `h1` (web) or the first semantics node (Flutter).
  - When a dialog opens, focus moves into it; when it closes, focus returns to the trigger.
  - When a row is deleted, focus moves to the next row (or the previous one if it was last, or the list heading if the list is now empty).
- **Not obscured:** sticky header, pinned Stage (compact) and composer must not cover the focused element (WCAG 2.4.11). Use `scroll-padding-top`/`bottom` equal to the sticky heights.

## 5. Drag, drop and paste

### Drag and drop (web)

- The **whole window** is a drop target while a file drag is in progress. The Stage shows the armed state (iris `armed`, brackets tightened, hint "Drop to look" / «أفلِت للبدء»).
- Only drags whose `dataTransfer.types` include `Files` arm the target. Text and link drags pass through.
- **Drop:**
  - A single accepted file → upload.
  - Multiple files → first file only, with a notice.
  - Rejected type or size → `error` state with specific copy (UX spec §11); the user stays on the screen.
- **Drop on the Session screen** offers "Start a new session with this image?" / «بدء جلسة جديدة بهذه الصورة؟» (Confirm / Cancel). It never replaces the current image.
- **Keyboard equivalent:** "Choose image" button and `O` shortcut.

### Paste (web)

- `Ctrl/Cmd+V` anywhere outside a text field: if the clipboard has an image, treat it like a drop.
- Inside the composer: text pastes normally. An image paste offers a new session (UX spec §7).
- A visible "Paste" button exists when the async Clipboard API (`navigator.clipboard.read`) is available. The browser's permission prompt is expected.
- An empty clipboard gives the hint "No image found on the clipboard." / «لا توجد صورة في الحافظة.»

### Mobile intake

- Camera, photo library and share-into-app (Should). No drag and drop in the MVP.

## 6. Keyboard

### 6.1 Standard keys

| Context | Key | Action |
|---|---|---|
| Anywhere | `Tab` / `Shift+Tab` | Next / previous focusable element |
| Buttons, links | `Enter`; `Space` (buttons) | Activate |
| Dialogs, menus, tooltips, Exploded View | `Esc` | Close and return focus |
| Radio groups, segmented controls, tabs | Arrow keys | Move selection. **In RTL, `ArrowLeft` moves to the next item** (visual direction, per WAI-ARIA APG) |
| Menus | `ArrowUp`/`ArrowDown`, `Home`/`End`, type-ahead | Navigate |
| Composer | `Enter` sends; `Shift+Enter` new line | IME-safe: no send while `isComposing` |
| Stage (focused, zoomed) | Arrow keys | Pan in image space (not mirrored) |
| Annotation list | `Tab` between items; `Enter` selects (zoom to region) | |

### 6.2 Application shortcuts (web)

Shortcuts use **`KeyboardEvent.code`** (physical key), so they work identically on Arabic and English layouts. They are active only when focus is not in a text input, `textarea` or `contenteditable`. They can be turned off in Settings → Accessibility (FR-05.13, WCAG 2.1.4).

| Key (`code`) | Where | Action |
|---|---|---|
| `?` (`Shift+Slash`) | Anywhere | Open the keyboard shortcuts dialog |
| `/` (`Slash`) | Session / History | Focus the composer / the search field |
| `O` (`KeyO`) | Workspace, Session | Choose a file (new session) |
| `D` (`KeyD`) | Session | Describe (or Measure, in basic mode) |
| `T` (`KeyT`) | Session | Read text |
| `F` (`KeyF`) | Session | Read document (fields) |
| `]` / `[` (`BracketRight` / `BracketLeft`) | Session | Next / previous plate. These are logical (by plate number) in both directions |
| `L` (`KeyL`) | Session | Toggle Exploded View (layers) |
| `A` (`KeyA`) | Session | Read aloud the focused plate or answer (latest if none focused); press again to stop |
| `C` (`KeyC`) | Session | Copy the focused plate's reading or text |
| `+` / `-` / `0` | Stage focused | Zoom in / out / fit |

- Browser and OS shortcuts are not overridden (`Ctrl/Cmd+F`, `Ctrl+L`, `Alt+Shift`, which switches layouts on Windows).
- Shortcuts are listed in the dialog in the current UI language, with key names localised ("مسافة" for Space).

## 7. Touch gestures (mobile and touch web)

| Gesture | Where | Action | Non-gesture alternative |
|---|---|---|---|
| Tap | Everywhere | Activate | – |
| Double-tap | Stage | Toggle 2× zoom at the tap point | Zoom buttons in the Stage toolbar |
| Pinch | Stage | Zoom 1×–4× | Zoom buttons |
| One-finger drag | Stage (zoomed) | Pan | Arrow buttons when a screen reader is active; "Fit" |
| Tap | Region | Select the region and its annotation | Tap the annotation |
| Long-press (500 ms) | Annotation, text block, answer | Context menu: Copy, Read aloud, Zoom to region | The row's visible overflow button |
| Pull to refresh | History | Refetch | "Refresh" in the app bar menu |
| Tap the Stage thumbnail bar | Session (collapsed Stage) | Expand the Stage | Button "Show image" / «اعرض الصورة» |
| Swipe on a History row | – | **Not used.** Deletion is never one swipe away | Overflow → Delete |
| Edge swipe back | iOS | System back (mirrors in RTL, handled by the OS) | App bar back button |

- With TalkBack or VoiceOver active, custom gestures are disabled where they conflict. Pinch and pan are replaced by the zoom buttons and an "Explore regions" list. Actions are exposed as custom accessibility actions (Flutter `CustomSemanticsAction`) on rows and annotations.
- Minimum target sizes are in FR-05.11. The minimum spacing between adjacent targets is 8 dp.

## 8. Feedback timing

| Elapsed | Feedback | Applies to |
|---|---|---|
| 0–100 ms | Press state; iris `armed`; button `busy`; optimistic question shown | All actions |
| ≥ 1 s | Status text ("Looking at the image…" / «جارٍ فحص الصورة…»), polite announcement once | Upload, analysis, answer, history load |
| ≥ 10 s | Elapsed seconds after the status ("· 14 s"), updated once per second visually and announced at most every 15 s. "Cancel" link appears | Analysis, answer |
| ≥ 120 s (client ceiling, spec) | Abort the client request and show the `provider_timeout` copy, noting the result may still appear later | Analysis, answer |
| Success | Result rendered with Focus pull; one polite announcement; success haptic (mobile) | |
| Transient confirmations | "Copied" / "Saved" for 2 s (M20); announced | Copy, inline saves |

Never show a numeric percentage for synchronous model work: no real progress signal exists in API v1.

## 9. Haptics (mobile)

| Event | iOS | Android | Notes |
|---|---|---|---|
| Capture shutter | `UIImpactFeedbackGenerator(.light)` | `HapticFeedbackConstants.CONFIRM` / light click | On release |
| Image received (ingest) | `.selection` | `CLOCK_TICK`-equivalent light tick | |
| Analysis or answer success | `UINotificationFeedbackGenerator(.success)` | `CONFIRM` | Once per result |
| Failure | `.error` | `REJECT` | Once |
| Copy | `.selection` | light click | |
| Destructive confirm | `UIImpactFeedbackGenerator(.medium)` | `LONG_PRESS`-equivalent | At the moment of confirmation |

- Flutter: use the `HapticFeedback` API, plus a platform channel only if finer types are needed.
- Respect the OS haptics setting and the in-app toggle (FR-05.12).
- At most one haptic per 500 ms. No haptics on scroll, during loops (detent) or for announcements.
- Haptics never carry information on their own. Every haptic event has a visual and announced counterpart.

## 10. Confirmations and destructive actions

| Action | Reversible? | Pattern |
|---|---|---|
| Rename, pin/unpin, add or remove a tag, change theme or language | Yes | Immediate; inline "Saved" |
| Sign out | Yes (sign back in) | Immediate, no dialog |
| Discard an unconfirmed camera capture | No (the photo exists only in memory) | Confirm: "Discard this photo?" / «تجاهل هذه الصورة؟» |
| Navigate away with unsent composer text | Text can be lost | Kept in memory per session for the app lifetime; no dialog |
| Delete session | **No** (hard delete, including files) | Destructive dialog naming the session (UX spec §12.3) |
| Delete account | **No** | Destructive dialog plus typed e-mail confirmation. All devices are signed out afterwards |

**Destructive dialog rules:**

- The title names the object ("Delete 'Invoice March'?"). The body says what is deleted and that it cannot be undone.
- The confirm label repeats the verb and object ("Delete session"), never just "OK" or "Yes".
- Initial focus is on the safe action. `Enter` does **not** confirm unless focus is on the confirm button.
- The confirm button is `danger`. In typed-confirmation dialogs it stays disabled (`aria-disabled`, with a reason) until the typed value matches, compared case-insensitively and trimmed.
- After success: navigate (if the current object is gone), announce the result, and move focus per §4.
- There is no undo, because the API performs hard deletes. "Undo" toasts are therefore prohibited, since they would imply recoverability.

## 11. Errors and recovery

- **Location:** errors appear next to their cause (field, plate, row), not in a distant toast. Global problems (offline, API unreachable) use the global notice slot.
- **Language:** plain cause plus next step (UX spec §11). No error codes in primary copy; `request_id` sits under "Details".
- **Focus:**
  - Form submission errors move focus to the first invalid field. With more than one error, focus goes to an error summary at the top of the form that links to each field.
  - Asynchronous errors (plates, answers) do not move focus; they are announced (`role="alert"` for user-initiated failures).
- **Preservation:** failed uploads keep the file (FR-00.9). Failed questions keep the question (FR-02.6). Auth expiry keeps composer text and the target route (`next`).
- **Retry:** an explicit "Try again" per failure, which creates a fresh request. There is no automatic retry for model calls (to avoid duplicate cost or load). Network-level GET requests (history, session) may retry once automatically after 1 s.
- **Rate limits:** show the time from `Retry-After`, and disable the affected action with that reason.

## 12. Forms and text input

- Labels sit above fields. Required fields are marked in text ("Required" / «مطلوب»), not by an asterisk alone.
- Validate on blur and on submit, not on every keystroke. The exception is the password length hint, which updates live as a polite status.
- Use correct `autocomplete`, `inputmode` and `dir` per field (Design System §6.11).
- IME composition (Arabic keyboards, voice input) never triggers submit or validation mid-composition.
- Text fields accept and preserve mixed-direction text. Caret movement follows the platform's logical order.

## 13. Clipboard and copy

- Copy actions write plain text in logical order. Field copy writes the value only. "Copy all" on a document plate writes `key: value` lines in reading order.
- Copied OCR text is exactly the extracted text, with no added headers. Exports (FR-04.5) carry provenance instead.
- Confirmation is shown via M20 and announced.

## 14. Assumptions

- A1. The 120 s client ceiling is a spec value, because the API does not state the provider timeout. Align it with the server's provider timeout once that is configured.
- A2. Shortcut letters are mnemonic in English only. In Arabic, the dialog lists them by physical key, which is acceptable because they are optional and can be disabled.
- A3. Android haptic constants depend on the API level. Fall back to `HapticFeedback.lightImpact()` where specific constants are unavailable.
