# Motion Design Guidelines

> Status: **Draft v1.0**. Motion language summary: [`CREATIVE_DIRECTION.md`](./CREATIVE_DIRECTION.md) §4. Tokens: `packages/design-tokens/tokens.json → motion`, `iris`. Generated CSS: `--dur-*`, `--ease-*`, `--stagger`, `--focus-blur`, `--focus-scale`. Values marked **(spec)** are not yet tokens.

## 1. Rules

1. **Motion explains state; it never decorates.** Every motion maps to a real event (a file arriving, a request in flight, a result).
2. **Motion never delays the user.** Content is interactive from the first frame of its entrance. No animation blocks input or delays focus. No intro sequences.
3. **Honest progress.** Detent and scan motions run only while a real request is in flight and stop the moment it settles. There is no fake progress percentage.
4. **Compositor-friendly.** Animate `transform` and `opacity` only. The documented exceptions are: `filter: blur` in Focus pull (bounded, see §5), SVG `stroke-dashoffset` in Ink (small paths), and WebGL uniforms in the iris hero.
5. **Optical things do not mirror.** Iris rotation is clockwise in both directions. Leader lines follow geometry, not text direction. Slide-in offsets use logical direction (inline-start), so they mirror.
6. **Reduced motion is a first-class design**, not a removal. Each motion has a specified alternative (§4). The global rule: every motion collapses to an opacity crossfade of at most `reducedMax` (120 ms), and the iris becomes a static state glyph plus text status.

## 2. Token reference

| Duration token | ms | CSS | Typical use |
|---|---|---|---|
| `instant` | 90 | `--dur-instant` | Press feedback, highlight toggles, shutter snap |
| `quick` | 160 | `--dur-quick` | Arm, notices, detent step, small state changes |
| `base` | 240 | `--dur-base` | Most UI transitions, disarm, error close |
| `deliberate` | 420 | `--dur-deliberate` | Focus pull, detent period, region draw |
| `cinematic` | 720 | `--dur-cinematic` | Recede, Exploded View open, scan sweep |
| `breath` | 6000 | `--dur-breath` | Iris idle breathing loop |
| `reducedMax` | 120 | `--dur-reduced-max` | Ceiling for every reduced-motion crossfade |

| Easing token | Cubic-bezier | Character | Use |
|---|---|---|---|
| `standard` | (0.4, 0, 0.2, 1) | Neutral | Default UI |
| `focus` | (0.2, 0, 0, 1) | Fast start, long resolve | Things coming into focus: plates, recede |
| `settle` | (0.16, 1, 0.3, 1) | Strong ease-out, no overshoot | Arrival and settle: arm, notices, reveal |
| `shutter` | (0.7, 0, 0.2, 1) | Hesitate then snap | Ingest, detent step |
| `exit` | (0.4, 0, 1, 1) | Accelerate away | Dismissals and exits |

Other tokens: `stagger` = 40 ms · `detentSteps` = 7 · `focusPull.blurPx` = 8 · `focusPull.scale` = 1.02 · `iris.blades` = 7.

Under `prefers-reduced-motion: reduce` or `[data-motion="reduced"]`, the generated CSS already clamps `quick`, `base`, `deliberate` and `cinematic` to 120 ms and sets `--focus-blur: 0px` and `--focus-scale: 1`. Components still have to switch to their reduced alternative (e.g. stop loops), because clamping durations alone does not stop infinite animations.

## 3. Iris state machine

Apertures come from `tokens.json → iris.apertures` (0 = closed, 1 = fully open).

| State | Aperture | Entry motion | Duration / easing | Loop | Meaning |
|---|---|---|---|---|---|
| `idle` | **0.18** | Close to 0.18 | `base` / `exit` | Breath: 0.18 ↔ 0.21 (spec amplitude 0.03) over `breath` 6000 ms, `standard`, alternate | Ready, nothing loaded |
| `armed` | **0.55** | Open to 0.55 | `quick` / `settle` | None | "I'm ready to look" (drag over, capture press-down, upload in flight) |
| `ingest` | **1.0** | Snap open, then settle | Snap `quick` / `shutter`; settle `base` / `settle` | None | Image received |
| `analysing` | **0.72** | Move to 0.72 | `base` / `standard` | Detent: blades rotate 1/7 turn (≈ 51.43°) per step; step move `quick` / `shutter`, step period `deliberate` (move + hold). Lumen ring rotates one revolution per 7 steps (linear). | Model is working (real request in flight) |
| `resolved` | **1.0** | Open to 1.0 | `base` / `settle` | Hold `deliberate`, then Recede (M7) | Result (or image) ready |
| `error` | **0.35** | Close to 0.35 + tremor | Close `base` / `standard`; tremor one cycle (+2°, −2°, 0; spec) within `quick`; ring → `danger` in `quick` | None | Something failed; see message |

### Transitions

| From | Event | To | Notes |
|---|---|---|---|
| `idle` | `FILE_DRAG_ENTER` (files only) / `CAPTURE_PRESS_DOWN` | `armed` | Text or link drags are ignored |
| `armed` | `FILE_DRAG_LEAVE` / `CAPTURE_CANCEL` | `idle` | Debounce drag-leave by `instant` to avoid flicker over child elements |
| `armed` | `UPLOAD_START` | `armed` | DetentIndicator is shown next to it. The iris stays at 0.55: upload is not model work. |
| `armed` | `UPLOAD_OK` | `ingest` | |
| `armed` | `UPLOAD_FAIL` / `VALIDATION_FAIL` | `error` | |
| `ingest` | settle complete | `resolved` | "Image ready". Then Recede to the header |
| `resolved` / header | `ANALYSIS_START` / `MESSAGE_START` | `analysing` | Header-size iris, plus the Stage scan line |
| `analysing` | `ANALYSIS_OK` / `MESSAGE_OK` | `resolved` | Stops at the next detent boundary but at most `quick` later, so the result is never delayed |
| `analysing` | `ANALYSIS_FAIL` / `MESSAGE_FAIL` | `error` | |
| `error` | `DISMISS` / `RETRY` / `NEW_FILE` | `idle` or `armed` | |
| any | `RESET` (navigate to Look) | `idle` | |

- Concurrent requests (e.g. a question while an analysis runs) share one `analysing` state that ends when the **last** in-flight request settles. Each failure shows its own message, and the iris enters `error` only if the last settled request failed.
- **Reduced motion:** the iris renders as a static glyph at the state's aperture with no loops, rotation or tremor. A text status sits next to it: "Ready" «جاهز» · "Ready to look" «جاهز للنظر» · "Image received" «استُلمت الصورة» · "Analysing" «جارٍ التحليل» · "Done" «تم» · "Something went wrong" «حدث خطأ». State changes crossfade in ≤ 120 ms.

## 4. Motion catalogue

| ID | Name | Purpose | Trigger | Duration | Easing | Delay / stagger | Properties | Reduced-motion alternative |
|---|---|---|---|---|---|---|---|---|
| M1 | Breath | Show readiness without demanding attention | Iris enters `idle` | `breath` loop | `standard` | – | Aperture (WebGL uniform / SVG blade `transform: rotate`) | Static at 0.18 |
| M2 | Arm | Acknowledge a file over the target or capture press | `FILE_DRAG_ENTER`, capture press-down | `quick` | `settle` | 0 | Aperture; Viewfinder brackets `translate` inward by `space.2` | Instant aperture swap; brackets static; hint text swaps by crossfade |
| M3 | Disarm | Return to rest | Drag leave, cancel | `base` | `exit` | 0 | Aperture; bracket `translate` | Crossfade ≤ 120 ms |
| M4 | Shutter | Decisive "received" | `UPLOAD_OK` | `quick` snap + `base` settle | `shutter` then `settle` | 0 | Aperture; image `opacity` | Crossfade image in ≤ 120 ms |
| M5 | Detent | Honest in-progress signal | Request in flight | Step `quick`, period `deliberate` | `shutter` per step | – | Blade `rotate` (51.43° steps); DetentIndicator tick `opacity` | Static glyph + "Analysing…" text with elapsed seconds after 10 s (text update, not motion) |
| M6 | Scan | Show that the machine is reading the image | Analysis in flight (Stage) | `cinematic` per sweep, `quick` pause between sweeps | `standard` | – | A 1 px Lumen line, `translateY` across the image (top → bottom; does not mirror) | None (status text only) |
| M7 | Recede | Continuity from hero to header | After `resolved` hold, or on first navigation to a session | `cinematic` | `focus` | Start after `deliberate` hold | Hero iris `transform: translate + scale` (FLIP) to the header mark rect; header mark `opacity` 0→1 in the last `quick` | Hero hidden; header mark appears by crossfade |
| M8 | Error tremor | Mark failure without alarm | Iris → `error` | Close `base`; tremor within `quick` | `standard` | 0 | Aperture; `rotate` ±2° (spec), once; ring colour crossfade | Static glyph at 0.35 in `danger`; message carries the meaning |
| M9 | Focus pull | Content arriving "into focus" | Image ingest; plate arrives; session opens | `deliberate` | `focus` | Plate after image: +`stagger` | `opacity` 0→1, `filter: blur(8px→0)`, `transform: scale(1.02→1)` | `opacity` only, ≤ 120 ms (generated CSS sets blur 0 and scale 1) |
| M10 | Reveal | Annotations appearing in order | Plate success | `base` each | `settle` | `stagger` 40 ms; at most 8 staggered (≤ 320 ms total), the rest at once | `opacity`, `translateY(4px → 0)` (spec) | All at once, crossfade ≤ 120 ms |
| M11 | Ink | Connect a finding to its region | Resolve (regions draw); hover, focus or select (leader line) | Regions `deliberate`; leader `base` | `focus` | Regions follow annotation stagger | SVG `stroke-dashoffset` (length → 0) | Regions and leader appear at full stroke immediately |
| M12 | Highlight | Link annotation ↔ region | Hover, focus or tap on either | `instant` | `standard` | 0 | Other regions' `opacity` → 0.4; highlight stroke layer `opacity` 0→1 (pre-rendered thicker stroke, no stroke-width animation) | Same end states, no transition |
| M13 | Explode | Separate the layers for transparency | Exploded View open / close | Open `cinematic`, close `deliberate` | Open `focus`, close `exit` | Layers +`stagger` | Plane `transform` (perspective, rotateX/Z, translateZ) | Flat layer toggle; crossfade ≤ 120 ms |
| M14 | Isolate | Focus one layer | Layer selected | `base` | `standard` | 0 | Other layers' `opacity` → 0.15 | Crossfade ≤ 120 ms |
| M15 | Disclose | Expand or collapse a plate or section | Disclosure toggle | `quick` | `standard` | 0 | Content `opacity` + `translateY(−4px → 0)`; height **snaps** (no layout animation) | Instant snap, content crossfade ≤ 120 ms |
| M16 | Notice | Bring a message in | Notice mounts / unmounts | In `quick`, out `quick` | In `settle`, out `exit` | 0 | `opacity`, `translateY(−4px → 0)` | Crossfade ≤ 120 ms |
| M17 | Dialog | Modal focus | Open / close | Open `base`, close `quick` | Open `settle`, close `exit` | Panel +`stagger` after scrim | Scrim `opacity`; panel `opacity` + `scale(0.98 → 1)` | Crossfade ≤ 120 ms, no scale |
| M18 | Route | Navigate without a cut | Route change | `quick` crossfade; History → Session thumbnail-to-Stage shared element `deliberate` | `standard` / `focus` | 0 | `opacity`; shared element via View Transitions API where supported (web) and `Hero` (Flutter) | Crossfade ≤ 120 ms, no shared element |
| M19 | Press | Immediate acknowledgement | Pointer down / tap | `instant` | `standard` | 0 | Overlay `opacity` (no scale) | Same (not vestibular) |
| M20 | Confirm | Transient "Copied" / "Saved" | Action success | In `quick`, hold 2000 ms (spec), out `quick` | `settle` / `exit` | 0 | Label crossfade | Same, ≤ 120 ms |
| M21 | Remove | Row deleted | 204 from delete | `base` | `exit` | 0 | Row `opacity` → 0, then removed (list reflows without animation) | Removed immediately; announcement only |
| M22 | Capture blink (mobile) | Confirm capture | Shutter | `instant` | `standard` | 0 | Full-screen `canvas` overlay `opacity` 0 → 0.3 → 0, once (spec) | None |

**Flashing:** nothing flashes more than once in any second (M22 is a single blink at ≤ 0.3 opacity), which satisfies WCAG 2.3.1.

## 5. Performance

### General

- Animate only compositor properties (§1 rule 4). Promote with `will-change` only during the animation, and remove it afterwards.
- **Focus pull blur:** applied only to the entering element (image or plate), never to the full page. Skipped (opacity + scale only) when `navigator.hardwareConcurrency <= 4` *and* the viewport is compact, or when `prefers-reduced-transparency`/`saveData` is set (spec heuristic).
- Infinite loops (Breath, Detent, Scan) pause on `visibilitychange` (hidden) and when the element is off-screen (`IntersectionObserver` / Flutter `VisibilityDetector` or `TickerMode`).
- **Long lists:** Reveal (M10) applies only to the first 8 items. Rows rendered later appear without motion.

### WebGL iris budget (web hero only)

| Budget | Value |
|---|---|
| Loading | Dynamic import after first paint and LCP, via `requestIdleCallback` (timeout 2 s). The SVG iris renders first and stays if the conditions below fail |
| Conditions | Breakpoint ≥ `expanded`; WebGL2 available; not reduced motion; not `saveData`; `navigator.deviceMemory` ≥ 4 where exposed |
| Chunk size | ≤ 250 KB gzipped (three.js + react-three-fiber + scene) (spec) |
| Geometry | ≤ 20k triangles, ≤ 10 draw calls, no post-processing passes |
| Resolution | DPR clamped to `min(devicePixelRatio, 2)` |
| Frame loop | `frameloop="demand"`: render only while animating (Breath counts) |
| Frame time | ≤ 4 ms GPU per frame on the reference device. Automatic fallback to SVG if the average frame time exceeds 20 ms over a 2 s window, or on `webglcontextlost` |
| Never | WebGL in the header, history rows or mobile web compact layouts |

### Flutter

- Iris is a `CustomPainter` inside a `RepaintBoundary`. Blade `Path`s are precomputed and `shouldRepaint` compares aperture and rotation only. No `saveLayer` in the loop.
- `AnimationController`s are disposed with their widget and use `TickerMode` to stop off-screen.
- Exploded View uses `Transform` with `Matrix4` perspective (`setEntry(3, 2, 0.001)`, spec); no `Opacity` widget over large subtrees (use `FadeTransition`).
- Respect `MediaQuery.disableAnimations` (iOS Reduce Motion / Android "Remove animations").

## 6. Testing motion

- Visual tests snapshot each iris state at rest (aperture only), in both reduced and full motion.
- An automated check confirms that, under reduced motion, no `animation-iteration-count: infinite` remains active and that no transition exceeds 120 ms.
- Manual: verify that Detent stops within `quick` of the response, and that no animation delays focus or input (type into the composer during Focus pull).

## 7. Assumptions

- A1. The Breath amplitude (0.03), tremor angle (2°), reveal offset (4 px), confirm hold (2 s), blur-skip heuristic, WebGL chunk budget and Flutter perspective entry are spec values pending tokenisation.
- A2. During upload the iris stays in `armed` with a DetentIndicator. `analysing` is reserved for model work, matching the Creative Direction definition.
- A3. After an ingest without analysis, the iris goes to `resolved` ("image ready") and recedes. The Creative Direction's "Result ready" is read as covering "image ready".
