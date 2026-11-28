# Creative Direction

> Status: **Decided** (v1.0). This is the source of truth for the visual identity. Mobile and web both implement it, and its tokens live in `packages/design-tokens/tokens.json`.

## 1. Brief

AI Vision Assistant helps people **see, understand and explore** images, documents and scenes. The founder wants an experience that reads as **human art-directed**: original, premium, crafted in its details. It must not look like a dashboard template or a chat clone, and it should avoid the usual "AI app" look of purple gradients on glass cards.

What makes this product different: **the machine's perception is the subject**. Most AI apps hide what the model looked at behind a chat bubble. This product's identity is built on making perception *visible*: framing, focusing, annotating and layering what was seen.

## 2. Three directions explored

### Direction I: "Instrument" (optical precision)

The product as a finely machined optical instrument, like a lens, a rangefinder or a microscope.

- **Material:** deep charcoal anodised surfaces, hairline engravings, machined edges.
- **Type:** precise grotesk with monospace micro-labels (`F/2.8 · 4032×3024 · 2.1 MB`).
- **3D:** a seven-blade iris aperture rendered in WebGL, with real blade geometry and rim lighting.
- **Motion:** aperture open/close, focus pulls (blur→sharp), stepped rotations like a lens detent.
- **Personality:** calm, expert, exact.
- **Strengths:** the strongest ownable symbol (the iris). Dark-first suits camera use. Its metaphor maps directly to "seeing".
- **Risks:** can drift into a cold sci-fi HUD cliché, and can feel technical for document and everyday use.

### Direction II: "Atlas" (editorial specimen plates)

Every analysis is a **plate** in a scientific atlas: numbered annotations, leader lines and captions set in a literary serif on warm paper.

- **Material:** warm paper, ink, letterpress restraint.
- **Type:** high-contrast editorial serif for display, humanist sans for reading.
- **3D:** almost none. Depth comes from layered paper and shadows.
- **Motion:** page-like reveals, ink-draw leader lines.
- **Personality:** curious, literate, humane.
- **Strengths:** the most original information design. Annotations are the most legible way to present findings. It's warm and trustworthy.
- **Risks:** a weak "intelligence/technology" signal, it's weak in dark environments (camera), and it gives 3D no real role.

### Direction III: "Prism" (abstract luminous intelligence)

Light refracting through glass. Violet and electric-blue gradients, frosted translucent layers, a particle depth-sphere.

- **Material:** glass, glow, haze.
- **Type:** geometric sans.
- **3D:** particle sphere, refractive glass shards.
- **Motion:** fluid morphing, glow pulses, parallax drift.
- **Personality:** futuristic, magical.
- **Strengths:** instant "AI" recognition and spectacular hero shots.
- **Risks:** it is **the generic AI aesthetic** the founder explicitly rejects. It's GPU-heavy, translucency fights text contrast and accessibility, and its 3D is decorative rather than meaningful.

### Comparison

| Criterion | I · Instrument | II · Atlas | III · Prism |
|---|---|---|---|
| Originality / ownability | High (iris mark) | High (plates) | Low (genre default) |
| Fit to "seeing" | Very high | High | Medium |
| Information clarity | Medium | Very high | Low |
| Meaningful 3D | Yes (aperture as state) | No | Decorative only |
| Accessibility / contrast | Good | Very good | Poor (translucency) |
| Camera / dark context | Very good | Poor | Good |
| Arabic + RTL editorial quality | Good | Very good | Medium |
| Implementation feasibility (Flutter + web) | Medium | High | Medium-low (perf) |

## 3. Chosen direction: **"Aperture Atlas"**

**Instrument's material world plus Atlas's editorial annotation system.**

The product is an *optical instrument that writes atlas plates*. The surfaces, the iris and the motion come from the instrument; the way findings are presented comes from the atlas. Prism's violet survives only as a tiny semantic accent for the machine's voice.

The product is dark-first ("Obsidian") because people use it with cameras and media. It has a true light theme ("Paper") inherited from Atlas for document work, and a high-contrast variant of each.

### 3.1 Signature elements (each one has a job)

1. **The Iris: signature 3D object and system state.**
   A seven-blade aperture. It is not decoration: **it is the system's state indicator and the upload target.**

   | State | Iris behaviour | Meaning |
   |---|---|---|
   | `idle` | Nearly closed (≈f/16) with a slow 6 s "breath" | Ready, nothing loaded |
   | `armed` | Opens to ≈f/5.6 when a file is dragged over or the capture button is pressed | "I'm ready to look" |
   | `ingest` | Snaps fully open (`shutter` easing), then settles | Image received |
   | `analysing` | Blades step-rotate in 1/7 turns (lens detents) with a lumen scan ring | Model is working (real request in flight) |
   | `resolved` | Holds fully open, then recedes into the header mark | Result ready |
   | `error` | Closes halfway with a single small tremor; ring turns danger | Something failed: see message |

   - **Web:** WebGL (three.js via react-three-fiber) for the hero, lazy-loaded, with an SVG fallback rendered first and kept when WebGL is unavailable or reduced motion is on.
   - **Header and small sizes:** SVG.
   - **Mobile:** `CustomPainter` with shaded blades (2.5D), driven by the same state machine.

2. **Viewfinder framing.** Images are never dropped in a rounded card. They sit on the **stage** inside viewfinder corner brackets and crop marks, with a monospace **meta strip** (dimensions, size, type, orientation). The frame is the visual language for "the machine is looking at this".

3. **Plates and annotations (the results).** Each analysis is a **Plate**:
   - A plate number (`PL. 014`) and a title in display serif, followed by a one-paragraph *reading* (the summary).
   - Then **numbered annotations** (①②③…). Where the model returned a location, each annotation links to a region on the image: hovering, focusing or tapping an annotation highlights its region, and vice versa.
   - Findings without coordinates are still numbered but are not drawn on the image. **We never draw boxes the model didn't return.**

4. **Exploded View: purposeful 3D depth.** An analysed image can be *exploded* into its stacked layers: **Source**, **Perception** (objects and regions) and **Text** (OCR blocks), tilted in perspective. Selecting a layer isolates it.
   - Its purpose is **transparency**: the user sees exactly what the machine detected, separated from the photo.
   - Built with CSS 3D transforms on web and `Matrix4` perspective on Flutter, both cheap and robust.
   - Reduced motion replaces it with a flat layer toggle.

5. **Interview-style conversation, not chat bubbles.** Q&A about an image reads like an annotated interview printed under the plate:
   - **The human voice** (questions) is set in display serif, preceded by a running index `Q1`, `Q2`.
   - **The machine voice** (answers) is set in reading sans, marked with a small iris glyph in *Iris violet*, followed by provenance (model, mode, time).
   - Demo or basic-mode answers carry a visible **DEMO / BASIC** stamp. This distinction is part of the design, not a footnote.

### 3.2 Semantic colour: colour means something

Colour is rationed. Large areas are tonal neutrals separated by hairlines. Three accents, each with one meaning:

| Token | Obsidian (dark) | Paper (light) | Meaning, and the only places it appears |
|---|---|---|---|
| **Ion** (electric blue) | `#4D8DFF` | `#1F5FE0` | **Human action**: primary actions, focus rings, links, the user's selection |
| **Lumen** (soft cyan) | `#6FE3EE` | `#00808C` | **Machine perception**: detection regions, OCR boxes, scan lines, the iris scan ring |
| **Iris** (violet) | `#A08CFF` | `#6A4FE0` | **Machine voice**: the AI answer glyph, provenance stamps |

The neutrals are **Obsidian** (`#0A0C0F` canvas → `#171B21` raised) and **Paper** (`#F3F1EC` canvas → `#FFFFFF` raised). The founder's references (deep charcoal, electric blue, electric violet, soft cyan) are kept, but each is assigned one meaning so the palette never turns into a gradient soup.

Gradients are not allowed, except the iris rim light and a 1-step tonal vignette on the stage.

### 3.3 Typography

Bilingual from day one, with Arabic treated as a first-class editorial script and not a fallback.

| Role | Latin | Arabic | Use |
|---|---|---|---|
| Display (human / editorial voice) | **Instrument Serif** | **Noto Naskh Arabic** (600) | Plate titles, hero, questions |
| Text / UI | **IBM Plex Sans** | **IBM Plex Sans Arabic** | Everything readable |
| Data / micro-labels | **IBM Plex Mono** | IBM Plex Sans Arabic (tabular) | Meta strips, plate numbers, provenance |

All of these fonts are OFL-licensed and free.

**Rules:**

- Latin micro-labels are uppercase with +0.08em tracking. **Arabic is never letter-spaced and never "uppercased"**: Arabic micro-labels use size and weight contrast instead.
- Arabic text gets about 1.12× line height and one step larger optical size than the Latin equivalent, because Arabic x-height reads smaller.
- Technical metadata uses Western digits in both locales (documented assumption; configurable later). Prose follows the locale.

### 3.4 Composition principles

- **Stage and Reading.** The workspace is a *light table*. The **Stage** (the image, framed) sits on one side and the **Reading** (plate, annotations, interview) on the other. The layout is asymmetric (about 7/5 on desktop), not a centred card grid. On mobile, the Stage pins at the top and the Reading scrolls under it.
- **Hairlines over boxes.** Surfaces are separated by 1px hairlines and tonal steps, not drop-shadowed rounded cards. Radii are small: 2px for instruments, 6px for controls, round only for the iris button.
- **Margins carry metadata.** Plate numbers, timestamps and provenance live in the margin column, like an atlas.
- **Logical layout only.** Everything is set with start/end (`margin-inline-start`, `EdgeInsetsDirectional`). RTL mirrors the composition: the Stage sits on the *right* in Arabic.
- **Things that must not mirror:** images, the iris rotation direction (optical, not textual), and media timelines.
- **One idea per screen.** Each screen has exactly one hero moment: the iris on the empty stage, the plate on results, the index on history.

### 3.5 Things we refuse

- Gradient blobs, glassmorphism, neon glows.
- Rounded card grids repeated on every screen. Chat bubbles.
- Emoji as icons. Stock "AI sparkle" icons.
- Fake skeleton shimmer that implies data exists.
- Motion that delays the user.
- Drawn detection boxes the model didn't return.
- Results styled as "AI" when no model ran.

## 4. Motion language summary

Full specification: [`MOTION_DESIGN_GUIDELINES.md`](./MOTION_DESIGN_GUIDELINES.md). Tokens: `packages/design-tokens/tokens.json → motion`.

- **Focus pull:** content enters blurred and slightly scaled (1.02), then resolves sharp. Used for plates and images arriving.
- **Shutter:** a fast, decisive open with `shutter` easing. Used for ingest and primary confirmations.
- **Detent:** stepped rotation or progress in discrete clicks rather than a smooth spinner. Used for analysis in progress, and honest because it's tied to a real request.
- **Ink:** annotation leader lines draw from the marker to the region.
- **Recede:** after a hero moment the iris shrinks into the header. Continuity, not a cut.
- **Reduced motion:** every one of these collapses to an opacity crossfade of 120 ms or less, and the iris becomes a static state glyph plus a text status.

## 5. Brand voice

- **Tagline:** EN "SEE. UNDERSTAND. EXPLORE." · AR «انظر. افهم. استكشف.»
- **Tone:** precise, warm, never hype. Plain verbs: *Look*, *Read*, *Ask*.
- **Errors and limitations:** written in plain language and never hidden. For example, "No vision model is configured, so this is a measured image report, not an AI description."
- **Never say "magic".** Never anthropomorphise beyond "I looked at…" in answers.
