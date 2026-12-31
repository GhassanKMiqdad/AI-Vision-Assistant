# Design System Specification: Aperture Atlas

> Status: **Draft v1.0**. Identity is decided in [`CREATIVE_DIRECTION.md`](./CREATIVE_DIRECTION.md). Values are **only** sourced from `packages/design-tokens/tokens.json` (v1.0.0) via the generated `apps/web/src/styles/tokens.css` (CSS custom properties) and `apps/mobile/lib/core/theme/tokens.g.dart`. Where this document lists a number, the token file wins if they ever disagree. Values that are not tokens are marked **(spec)** and are candidates for future tokens.

## 1. Principles in one table

| Principle | Rule | Source |
|---|---|---|
| Colour means something | Ion = human action, Lumen = machine perception, Iris = machine voice. No other uses. | CD §3.2 |
| Hairlines over boxes | Separate with 1 px hairlines and tonal steps, not drop-shadowed rounded cards | CD §3.4 |
| One hero per screen | Iris (empty), Plate (results), Index (history) | CD §3.4 |
| Logical layout only | `inline-start/end`, `EdgeInsetsDirectional`; Stage on the right in Arabic | CD §3.4 |
| Never fake perception | No region without a returned `box`; no machine-voice styling for non-model output | CD §3.5 |

## 2. Colour tokens

CSS variable: `--c-<kebab-name>` (e.g. `--c-text-primary`). Dart: `AvaPalette.<camelName>`.

| Token | Obsidian | Paper | Obsidian HC | Paper HC | Role |
|---|---|---|---|---|---|
| `canvas` | `#0A0C0F` | `#F3F1EC` | `#000000` | `#FFFFFF` | App background |
| `surface` | `#111419` | `#FAF9F6` | `#0A0A0A` | `#FFFFFF` | Reading column, panels |
| `raised` | `#171B21` | `#FFFFFF` | `#141414` | `#FFFFFF` | Menus, dialogs, popovers |
| `sunken` | `#07080A` | `#E9E6DF` | `#000000` | `#F0F0F0` | Stage bed, input wells |
| `hairline` | `#232831` | `#D9D5CC` | `#8A8A8A` | `#4D4D4D` | Decorative separators only |
| `lineStrong` | `#5E6676` | `#8F887B` | `#FFFFFF` | `#000000` | Control borders, viewfinder brackets |
| `textPrimary` | `#EEF0F3` | `#101318` | `#FFFFFF` | `#000000` | Body and headings |
| `textSecondary` | `#A4ACB9` | `#474D57` | `#E6E6E6` | `#1A1A1A` | Supporting text |
| `textTertiary` | `#7E8696` | `#5F6570` | `#CCCCCC` | `#333333` | Micro-labels, meta |
| `ion` | `#4D8DFF` | `#1F5FE0` | `#7FB0FF` | `#0039A6` | Human action: primary buttons, links, selection |
| `onIon` | `#04070D` | `#FFFFFF` | `#000000` | `#FFFFFF` | Text and icons on Ion |
| `lumen` | `#6FE3EE` | `#00737E` | `#9FF6FF` | `#004D55` | Machine perception: regions, scan line, iris ring |
| `iris` | `#A08CFF` | `#6A4FE0` | `#C7BAFF` | `#3D1FB8` | Machine voice: answer glyph, provenance stamp |
| `success` | `#5BD69A` | `#1E7A4C` | `#7DF0B5` | `#0B5530` | Confirmations |
| `warning` | `#F2B65A` | `#8A5700` | `#FFD08A` | `#5C3A00` | Quality warnings, low confidence |
| `danger` | `#FF7A7A` | `#B42D2D` | `#FFA3A3` | `#8A1414` | Errors, destructive |
| `focusRing` | `#4D8DFF` | `#1F5FE0` | `#FFFFFF` | `#000000` | Focus indicator |
| `scrim` | `#000000B3` | `#101318A6` | `#000000E6` | `#000000CC` | Dialog backdrop |

> **Note on Paper Lumen:** CREATIVE_DIRECTION §3.2 lists Paper Lumen as `#00808C`; `tokens.json` defines `#00737E`. **The token value is authoritative.** It is darker, which helps contrast on Paper (4.96:1 on canvas). The Creative Direction table should be updated to match; that is outside this document's ownership.

### 2.1 Verified contrast (computed from token values, WCAG 2.x relative luminance)

Minimums are the `contrastPairs` declared in `tokens.json`.

| Pair | Min | Obsidian | Paper | Obsidian HC | Paper HC |
|---|---|---|---|---|---|
| textPrimary / canvas | 7.0 | 17.15 | 16.49 | 21.00 | 21.00 |
| textPrimary / surface | 7.0 | 16.16 | 17.68 | 19.80 | 21.00 |
| textSecondary / canvas | 4.5 | 8.56 | 7.54 | 16.83 | 17.40 |
| textSecondary / raised | 4.5 | 7.55 | 8.51 | 14.76 | 17.40 |
| textTertiary / canvas | 4.5 | 5.35 | 5.19 | 13.08 | 12.63 |
| textTertiary / surface | 4.5 | 5.04 | 5.57 | 12.33 | 12.63 |
| onIon / ion | 4.5 | 6.31 | 5.57 | 9.56 | 9.83 |
| ion / canvas | 4.5 | 6.13 | 4.93 | 9.56 | 9.83 |
| lumen / canvas | 3.0 | 12.96 | 4.96 | 17.10 | 9.58 |
| iris / canvas | 4.5 | 7.17 | 4.89 | 11.90 | 10.06 |
| danger / canvas | 4.5 | 7.76 | 5.55 | 11.02 | 9.59 |
| warning / canvas | 4.5 | 10.83 | 5.40 | 14.64 | 10.19 |
| success / canvas | 4.5 | 10.75 | 4.72 | 15.00 | 8.91 |
| lineStrong / canvas | 3.0 | 3.39 | 3.11 | 21.00 | 21.00 |
| focusRing / canvas | 3.0 | 6.13 | 4.93 | 21.00 | 21.00 |
| *hairline / canvas (informative)* | – | 1.32 | 1.30 | 6.08 | 8.45 |

**Consequences:**

1. `hairline` (≈1.3:1 in standard themes) is **decorative only**. Any boundary that identifies an interactive control (inputs, toggles, unselected segmented items) uses `lineStrong` (≥ 3:1, WCAG 1.4.11).
2. `lumen` meets only 3:1 in the guaranteed set, so it is for **non-text** marks (strokes, rings, scan lines). Never set body text in Lumen.
3. Contrast of overlays **against image content** cannot be guaranteed. Region strokes therefore use a dual stroke (§6.6).
4. In Paper, `iris` (4.89) and `success` (4.72) pass AA for text only on `canvas`, `surface` and `raised`. Do not place them on `sunken`.

## 3. Typography

### 3.1 Families

| Role | Latin | Arabic | CSS variable |
|---|---|---|---|
| Display (human / editorial voice) | Instrument Serif | Noto Naskh Arabic (600 for Arabic display) | `--font-display` |
| Text / UI | IBM Plex Sans | IBM Plex Sans Arabic | `--font-text` |
| Data / micro-labels | IBM Plex Mono | IBM Plex Sans Arabic (tabular figures) | `--font-mono` |

Under `:lang(ar)` the generated CSS reorders the stacks so Arabic faces lead. All fonts are OFL. Web loads them with `font-display: swap` and subsets them (Arabic and Latin as separate unicode-range files). **Target:** font files are bundled or self-hosted, with no runtime third-party font CDN (privacy, offline). Today they are fetched from Google Fonts at build time (web) and at runtime (mobile `google_fonts`). This is tracked as risk R-10 in [`../governance/RISKS_AND_OPEN_DECISIONS.md`](../governance/RISKS_AND_OPEN_DECISIONS.md).

### 3.2 Type scale (from `tokens.json → type`)

| Token | Size px | Line height | Family | Weight | Tracking (em) | Arabic size px (×1.06) | Arabic LH (×1.12) | Use |
|---|---|---|---|---|---|---|---|---|
| `displayXL` | 72 | 1.02 | display | 400 | −0.02 | 76.3 | 1.142 | Workspace hero tagline (expanded+) |
| `displayL` | 48 | 1.06 | display | 400 | −0.015 | 50.9 | 1.187 | Hero on medium; empty-state headlines |
| `displayM` | 34 | 1.12 | display | 400 | −0.01 | 36.0 | 1.254 | Plate titles, page `h1` |
| `title` | 22 | 1.25 | text | 500 | −0.005 | 23.3 | 1.400 | Session title, section headings, questions on compact |
| `bodyL` | 18 | 1.55 | text | 400 | 0 | 19.1 | 1.736 | Plate reading (summary) |
| `body` | 16 | 1.55 | text | 400 | 0 | 17.0 | 1.736 | Default text, answers |
| `small` | 14 | 1.45 | text | 400 | 0 | 14.8 | 1.624 | Snippets, helper text |
| `label` | 13 | 1.3 | text | 500 | 0.01 | 13.8 | 1.456 | Buttons, field labels |
| `micro` | 11 | 1.3 | mono | 500 | 0.08, uppercase (Latin) | 11.7 | 1.456 | MetaStrip, plate numbers, provenance |

Arabic tracking is always `0` (`arabicAdjust.tracking`).

### 3.3 Rules

1. **Arabic is never letter-spaced and never transformed.** `text-transform: uppercase` applies only under `:lang(en)`. Arabic micro-labels gain emphasis through weight (500 to 600) and size, not case.
2. **Display serif carries the human voice** (plate titles, questions, hero). The machine voice (answers) is always in text sans.
3. **Measure:** reading text is 60–75 characters (Latin) or 50–65 (Arabic) per line, which is ~34 rem for `bodyL`. Larger widths add margin, not longer lines.
4. **Numerals:** technical metadata uses Western digits with tabular figures (`font-variant-numeric: tabular-nums`). Prose uses `Intl.NumberFormat(locale)`.
5. **Minimum sizes:** 16 px for body on mobile web (prevents iOS zoom on focus), 11 px only for `micro` labels, which are never the only carrier of essential information.
6. **Units:** web sizes in `rem` (the generated CSS already does this) so the browser text size scales everything. Flutter uses `TextScaler` and never clamps below the OS setting.
7. **Mixed script in one line:** Latin within Arabic text inherits the Arabic stack's Latin fallback (Plex Sans), so it aligns optically. Do not switch the paragraph's family.

## 4. Space, radius, lines

| Token | px | CSS | Typical use |
|---|---|---|---|
| `space.0` | 0 | `--space-0` | – |
| `space.1` | 4 | `--space-1` | Icon-to-label gap |
| `space.2` | 8 | `--space-2` | Inside compact controls |
| `space.3` | 12 | `--space-3` | Control padding (block) |
| `space.4` | 16 | `--space-4` | Compact page margin, control padding (inline) |
| `space.5` | 24 | `--space-5` | Gutter; between plate sections |
| `space.6` | 32 | `--space-6` | Medium page margin; between plates |
| `space.7` | 48 | `--space-7` | Expanded page margin |
| `space.8` | 64 | `--space-8` | Hero spacing |
| `space.9` | 96 | `--space-9` | Workspace vertical rhythm (expanded+) |
| `space.10` | 128 | `--space-10` | Wide hero |

| Radius token | px | Use |
|---|---|---|
| `radius.none` | 0 | Stage, plates, rows |
| `radius.instrument` | 2 | Viewfinder elements, stamps, tags, region strokes |
| `radius.control` | 6 | Buttons, inputs, menus, dialogs |
| `radius.round` | 9999 | Iris button only (and the switch thumb) |

`hairline` = 1 px. Separators are `1px solid var(--c-hairline)`, and control borders are `1px solid var(--c-line-strong)`.

**Elevation:** there are no drop shadows in standard themes. Popovers and dialogs use `raised` plus a hairline and the `scrim` behind them. A single soft shadow (spec: `0 8px 24px rgb(0 0 0 / .35)`, Obsidian only) is allowed for menus floating over the Stage.

## 5. Layout grid and breakpoints

Breakpoints are from `tokens.json → breakpoint`. Columns, gutters and margins are **(spec)** built from space tokens.

| Name | Min width | Columns | Gutter | Page margin | Stage / Reading |
|---|---|---|---|---|---|
| `compact` | 0 | 4 | 16 (`space.4`) | 16 | Stacked: Stage pinned top, Reading scrolls below |
| `medium` | 720 | 8 | 24 (`space.5`) | 32 (`space.6`) | 4 / 4 |
| `expanded` | 1080 | 12 | 24 | 48 (`space.7`) | 7 / 5; Reading's first column is the margin column |
| `wide` | 1440 | 12 | 24 | 64 (`space.8`), max content 1600 (spec) | 7 / 5; margin column for plate number, time, provenance |

- **RTL:** the grid mirrors. In `ar`, the Stage occupies columns 12→6 (right) and the Reading columns 5→1.
- **Stage sizing:** on expanded and wider, the Stage is `position: sticky` at `top: header height + space.5`, with height `calc(100dvh - header - space.7)`. The image is contained.
- **Reflow:** at 320 CSS px and at 400% zoom, everything is single column. The Stage becomes a thumbnail bar (UX spec §5).

## 6. Component catalogue

Each component lists anatomy, variants, states, accessibility and do/don't. Names are shared across web (React) and mobile (Flutter widgets, `Ava` prefix, e.g. `AvaPlate`).

### 6.1 Iris

- **Purpose:** the signature 3D object. It is the system state indicator and the upload target.
- **Anatomy:** seven blades (`iris.blades`), aperture opening, rim (rim light is the only gradient allowed), Lumen scan ring (analysing), and a centre target (drop zone hit area).
- **Variants:**
  - `hero`: web WebGL (react-three-fiber), lazy-loaded, with an SVG fallback rendered first; mobile `CustomPainter` 2.5D. Sizes 160 px on compact, 280 px on expanded.
  - `mark`: SVG, 24 px, in the header.
  - `glyph`: SVG, 14–16 px, beside answers (Iris violet, static).
  - `button`: mobile capture, 72 dp, round.
- **States:** `idle`, `armed`, `ingest`, `analysing`, `resolved`, `error`. Apertures and timing are in [`MOTION_DESIGN_GUIDELINES.md`](./MOTION_DESIGN_GUIDELINES.md) §3.
- **Colour:** blades `lineStrong` → `textSecondary` tonal; ring `lumen`; error ring `danger`; glyph `iris`.
- **A11y:**
  - The hero is `role="img"` with an accessible name reflecting state ("Ready" / «جاهز», "Analysing" / «جارٍ التحليل»…). State changes are announced by the page live region, not by the iris itself, to avoid duplicates.
  - As an upload target, the actionable element is the adjacent "Choose image" button, so the iris is never the only control.
  - The mobile `button` variant is a real button labelled "Capture image".
- **Do:** tie `analysing` strictly to a real in-flight request.
- **Don't:** use the iris as a decorative spinner, recolour it per brand campaign, or mirror its rotation in RTL.

### 6.2 Viewfinder

- **Purpose:** frames anything the machine is looking at.
- **Anatomy:** four corner brackets (L-shapes, 1 px `lineStrong`, arm length 24 px (spec)), optional crop marks at mid-edges, an inset `sunken` bed with a one-step vignette.
- **Variants:** `stage` (full), `mini` (history thumbnails; 8 px arms), `camera` (over live preview; `textPrimary` at 80% for visibility on video).
- **States:**
  - `rest`.
  - `armed`: brackets move inward by `space.2` with `standard` easing, `quick` duration.
  - `focus-visible`: when the Stage is focused, a `focusRing` 2 px outline outside the brackets.
  - `error`: brackets turn `danger` for `base` duration, then return to rest.
- **A11y:** decorative (`aria-hidden`). The framed image carries the semantics.
- **Don't:** round the corners or add a drop shadow.

### 6.3 MetaStrip

- **Purpose:** monospace technical facts about the image.
- **Anatomy:** micro labels separated by `·` with `space.2` padding: dimensions, size, type, orientation, pages.
- **Variants:** `stage` (under the image), `row` (in History, condensed: dimensions plus type).
- **A11y:**
  - Rendered as a `<dl>` (visually inline), or the Flutter `Semantics(label:)` equivalent, with expanded names: "Dimensions 4032 by 3024 pixels, size 2.1 megabytes, JPEG, landscape".
  - The `×` is not read literally.
- **Arabic:** labels in Plex Sans Arabic, weight 600, no tracking. Values keep Western digits and are LTR-isolated (`<bdi dir="ltr">`).

### 6.4 Plate

- **Purpose:** one analysis rendered as an atlas plate.
- **Anatomy:** margin column (number `PL. 001`, time, ProvenanceStamp) · title (`displayM`) · reading (`bodyL`) · Notices · findings (Annotations) · measurements (collapsible) · tags · action row. Hairline above each plate. No card container.
- **Variants:** `describe`, `ocr`, `document`, `basic`, `demo`, `failed`. Content differences are in UX spec §6.
- **States:** `analysing` (shell only), `expanded`, `collapsed` (header row only: number, title, stamp, chevron), `failed`.
- **A11y:**
  - `<article aria-labelledby>` with heading `h2` "PL. 002 · Extracted text".
  - Its accessible description begins with the mode ("Live, model qwen2.5vl 7b" or "Basic mode, no vision model").
  - Collapse uses a disclosure button with `aria-expanded`.
- **Do:** omit sections with no data.
- **Don't:** show empty placeholders, or style a `basic` plate with the iris glyph.

### 6.5 Annotation

- **Purpose:** a numbered finding (object, text line or field).
- **Anatomy:** marker (circled number ① in a 20 px ring; `lumen` stroke when the finding has a region, `lineStrong` when it does not) · label/text · optional confidence (`micro`) · optional low-confidence flag · copy action (text and fields).
- **States:**
  - `rest`.
  - `hover`/`focus`: row background `sunken`; the linked region is highlighted.
  - `selected` (tap, or Enter on mobile/keyboard): Ion left/inline-start rule 2 px; Stage zooms to the region if zoom is supported.
  - `low-confidence`: `warning` text label plus a dashed marker ring. The label is never conveyed by colour alone.
- **Leader line (Ink):** drawn from the marker toward the region on the Stage side, only on expanded and wider screens, only for the hovered or selected annotation (to avoid clutter). Lumen, 1 px.
- **A11y:**
  - List semantics (`<ol>`).
  - Each item's name: "Finding 2: bicycle, confidence 87%, has a region on the image" or "Line 3, low confidence: …".
  - The marker's number is not read twice.
- **Don't:** draw a marker on the Stage for findings without a box.

### 6.6 RegionOverlay

- **Purpose:** draw the regions the model returned (normalised `Box`, origin top-left of the preview).
- **Anatomy:** a rectangle per region, positioned in image space; a dual stroke (outer 1 px `canvas` at 70% opacity, inner 1.5 px `lumen`) so it is visible on any photo; a number tab at the box's top inline-start corner (in image coordinates; it does not mirror). Text regions use a 1 px stroke and a tinted fill at 12% Lumen.
- **States:**
  - `rest`: stroke only.
  - `highlight`: stroke 2.5 px, others dim to 40% opacity.
  - `selected`: as highlight, with a number tab in `ion`.
  - `low-confidence`: dashed stroke.
- **A11y:**
  - On web, regions are SVG elements with `aria-hidden` (the annotation list is the accessible equivalent).
  - Pointer and touch interactions on regions mirror annotation focus.
  - Forced-colors mode: strokes use `CanvasText` / `Highlight`.
- **Hard rule:** render only from `box !== null`. There are no inferred or "approximate" regions.

### 6.7 ExplodedView

- **Purpose:** separate Source, Perception and Text layers for transparency.
- **Anatomy:** three planes (`transform: perspective(1200px) rotateX(55deg) rotateZ(-30deg)` (spec) and `translateZ` offsets of 0/60/120 px (spec)) with a label tab per layer, plus a layer selector (radio group).
- **States:** `closed`, `opening` (motion), `open`, `isolated(layer)`, `disabled-layer`.
- **Reduced motion and small screens:** a flat layer toggle with a crossfade, with no 3D at compact widths.
- **A11y:** the radio group is labelled "Layers" / «الطبقات». Each layer's description gives its item count ("Text layer, 14 lines").

### 6.8 InterviewThread

- **Purpose:** Q&A as an annotated interview.
- **Anatomy:**
  - Exchange = question block (index `Q1` micro, text in display serif) + answer block (iris glyph, body text, ProvenanceStamp, grounding note, actions).
  - Exchanges are separated by a hairline and `space.5`.
- **Variants:** answer `live`, `basic` (no glyph, BASIC stamp), `demo` (DEMO stamp), `failed` (danger Notice inline, "Try again").
- **States:** `sending` (question shown, detent indicator), `answered`, `failed`.
- **A11y:**
  - Rendered as a list of `article`s. A question is announced as "Question 1"; an answer as "Answer, live mode, model …".
  - New answers are announced politely, once.
  - The composer is a labelled `textarea` ("Ask about this image" / «اسأل عن هذه الصورة»).
- **Don't:** use bubbles, avatars, or left/right alignment by speaker.

### 6.9 ProvenanceStamp

- **Purpose:** say which machine produced a result.
- **Anatomy:** `micro` mono, in Iris violet for `live`, with segments `PROVIDER · MODEL · MODE · DURATION`. 2 px radius outline. In Arabic, the provider and model stay Latin and are LTR-isolated, while the mode word is localised («مباشر» / «أساسي» / «تجريبي»).
- **Variants:**

  | Mode | Visual | Text |
  |---|---|---|
  | `live` | Iris outline, Iris text | `OLLAMA · QWEN2.5VL:7B · LIVE · 6.4 S` |
  | `basic` | `warning` outline, solid label **BASIC** | `BASIC · NO VISION MODEL` / «أساسي · لا يوجد نموذج رؤية» |
  | `demo` | `danger` outline, solid label **DEMO** | `DEMO · ILLUSTRATIVE DATA` / «تجريبي · بيانات توضيحية» |

- **A11y:**
  - The full spoken form is "Produced by Ollama, model qwen2.5vl 7b, live mode, in 6.4 seconds".
  - BASIC and DEMO are always in the accessible name of the parent plate or answer (FR-05.9).
- **Don't:** abbreviate away the mode, or hide the stamp behind a tooltip.

### 6.10 Buttons

| Variant | Visual | Use |
|---|---|---|
| `primary` | `ion` fill, `onIon` label, radius `control` | One per region: "Choose image", "Describe", "Sign in" |
| `secondary` | Transparent, 1 px `lineStrong` border, `textPrimary` label | Other analysis kinds, "Paste" |
| `ghost` | No border, `textSecondary` label, `sunken` on hover | Toolbars, copy, read aloud |
| `danger` | `danger` border and label (secondary style); a filled `danger` with `onIon`-equivalent text only in the confirm dialog | Delete |
| `icon` | Ghost, square, with a visible tooltip and an accessible name | Stage tools |
| `iris` | See Iris `button` variant | Mobile capture |

- **Sizes:** 40 px high (default web), 48 dp (mobile), 32 px (dense toolbars, with a 44 px hit area preserved via padding).
- **States:** rest · hover (overlay +6% `textPrimary`) · pressed (overlay +12%, translateY 0; no scale) · focus-visible (2 px `focusRing` outline, 2 px offset) · disabled (40% opacity, not focusable *unless* it carries an explanation, in which case use `aria-disabled` and keep it focusable) · busy (label stays, detent indicator at inline-end, `aria-busy`).
- **Don't:** use gradients, glows, or icons without labels for primary actions.

### 6.11 Inputs

- **Text field / textarea:**
  - `sunken` fill, 1 px `lineStrong` border, radius `control`, `space.3`/`space.4` padding.
  - The label always sits above the field (no placeholder-as-label).
  - Helper and error text sit below.
  - States: rest, hover (border `textSecondary`), focus (2 px `focusRing`), invalid (border `danger` plus error text with an icon; `aria-invalid`, `aria-describedby`), disabled, read-only.
- **Search field:** with a clear button (accessible name "Clear search").
- **Segmented control / radio group:** language, theme, contrast and answer language. The selected item has an `ion` underline at 2 px plus `textPrimary`; unselected items use `lineStrong` boundaries.
- **Switch:** with a visible on/off text label; thumb uses radius `round`.
- **Direction:** e-mail, URL and password fields are `dir="ltr"`. Other text fields use `dir="auto"`. Labels align to inline-start.

### 6.12 Dialogs

- **Anatomy:** `scrim` backdrop, `raised` panel with a hairline border and radius `control`, max width 480 px; title (`title`), body, actions row at inline-end (Cancel first, then Confirm).
- **Variants:** `confirm`, `destructive` (confirm button `danger`; optional typed-confirmation field).
- **Behaviour:** modal (`<dialog>` / `showModal`; Flutter `showDialog`), focus trapped, initial focus on the safe action, Esc closes, focus returns to the trigger.
- **A11y:** `role="alertdialog"` for destructive dialogs, `aria-labelledby`/`aria-describedby`.

### 6.13 Notices

| Variant | Colour | Icon | Use |
|---|---|---|---|
| `info` | `textSecondary` text, `lineStrong` inline-start rule | Info | Basic mode explanation, privacy notes |
| `warning` | `warning` rule and icon | Triangle | Quality, low confidence, truncation |
| `danger` | `danger` rule and icon | Octagon | Errors |
| `success` | `success` rule and icon | Check | Confirmations (inline, transient) |

- **Anatomy:** 3 px inline-start rule, icon, text (`small`/`body`), optional action, optional dismiss. Background is `surface` (no tinted fills, keeping contrast predictable).
- **Placement:** `global` (under the header), `plate` (top of a plate), `inline` (field or row).
- **A11y:** errors that result from a user action use `role="alert"`; other notices are static text, announced through the page's polite live region when they appear. Icons are decorative because the text carries the meaning.

### 6.14 Supporting components

| Component | Notes |
|---|---|
| **DetentIndicator** | A 7-tick ring (or a 7-segment bar inline) that advances one tick per `deliberate` interval while a request is in flight. It is never shown without a request. Accessible as `role="status"` text, not a progressbar with a fake value. |
| **HistoryIndex row** | See UX spec §9. Hairline separated. The whole row is one link; the overflow menu is a separate button. |
| **Tag** | `micro` text, 1 px `lineStrong`, radius `instrument`. Removable tags have a 24 px minimum hit target. |
| **Tooltip** | `raised`, `small` text. Shown on hover after 500 ms and on focus immediately. Dismissible with Esc (WCAG 1.4.13). Never the only place for essential information. |
| **Header / Nav** | See Information Architecture §4. |

## 7. Iconography

- 1.5 px stroke, 20 px grid, square caps; optical icons (aperture, viewfinder, layers) are drawn to match the iris geometry.
- No emoji and no "AI sparkle" icons (CD §3.5).
- **Directional icons** (back, forward, chevrons, send) mirror in RTL. **Non-directional icons** (camera, iris, zoom, play) do not. "Read aloud" (speaker) does not mirror. Media progress does not mirror.

## 8. Theming implementation

- **Web:**
  - `data-theme="obsidian|paper"` and `data-contrast="high"` on `<html>`. A Match-system mode maps `prefers-color-scheme` and `prefers-contrast: more`.
  - `data-motion="reduced"` is the in-app override.
  - `forced-colors: active` keeps borders and focus rings visible using system colours.
- **Flutter:** `ThemeData` built from `AvaPalette`. High contrast follows `MediaQuery.highContrast` (iOS) or a manual setting. Reduced motion follows `MediaQuery.disableAnimations`.

## 9. Assumptions

- A1. Grid column, gutter and max-width values, bracket arm lengths, Exploded View transforms and menu shadow are **spec values** pending tokenisation.
- A2. The Paper Lumen discrepancy (§2) is resolved in favour of `tokens.json`.
- A3. Icon set: custom-drawn for optical icons plus an OFL/ISC-licensed outline set (e.g. Lucide) for generic icons, restyled to 1.5 px. Final choice during MVP hardening.
