# AI Vision Assistant — Web

Next.js (App Router) client for the **Aperture Atlas** identity
(`docs/design/CREATIVE_DIRECTION.md`). It talks only to its own origin; `/api/v1/*`
is proxied to the FastAPI service (`services/api`) so the httpOnly auth cookies stay
first-party. Arabic is the default locale (RTL); English is the second.

## Run

```bash
cd apps/web
pnpm install
cp .env.example .env.local      # AVA_API_URL=http://localhost:8000
pnpm dev                        # http://localhost:3000 → redirects to /ar
```

The API must be running for real use. The end-to-end suite does **not** need it: it
fakes the v1 contract in the browser with `page.route` (`e2e/mock-api.ts`).

## Environment

| Variable      | Default                 | Purpose                                         |
| ------------- | ----------------------- | ----------------------------------------------- |
| `AVA_API_URL` | `http://localhost:8000` | FastAPI base URL; target of the `/api/v1/*` rewrite |

No secrets, analytics or paid services. Fonts (all OFL) are fetched by `next/font`
at build time and self-hosted.

## Scripts

| Script           | What it does                                                                 |
| ---------------- | ---------------------------------------------------------------------------- |
| `pnpm dev`       | Dev server (Turbopack)                                                       |
| `pnpm build`     | Production build                                                             |
| `pnpm start`     | Serve the production build                                                   |
| `pnpm lint`      | ESLint (`next/core-web-vitals` + TypeScript), zero warnings allowed          |
| `pnpm typecheck` | `next typegen && tsc --noEmit` (strict)                                      |
| `pnpm test`      | Vitest + Testing Library unit tests (`src/**/*.test.ts(x)`)                  |
| `pnpm e2e`       | Playwright: builds, starts on :3100, runs all specs below                    |
| `pnpm e2e:visual` | Visual comparisons in the pinned Playwright image (Docker; build first)       |
| `pnpm tokens`    | Regenerates `src/styles/tokens.css` from `packages/design-tokens/tokens.json` |
| `pnpm gen:api`   | Regenerates `src/lib/api/schema.gen.ts` from `packages/shared-contracts/openapi.json` (openapi-typescript) |
| `pnpm check:api` | Regenerates into a temp file and fails if `schema.gen.ts` is stale (run in CI) |

`pnpm e2e` builds first; set `E2E_SKIP_BUILD=1` to reuse an existing build. It uses the
preinstalled Chromium at `/opt/pw-browsers/chromium` (override with `PW_CHROMIUM`).
Specs:

- `flow`, `agent`, `a11y`: the user journeys, the agent, and axe (no serious/critical violations).
- `layout`: contracts pixels don't prove. Upload actions on screen at 360×800 and 390×844, 200% text
  without sideways scroll, the composer above an open keyboard, page-specific boxes, boxes glued to
  the image while zooming, honest failed sign-out, honest recovery, theme surviving hydration.
- `visual`: `toHaveScreenshot` baselines in `e2e/visual.spec.ts-snapshots/` (360, 390, 820, 1440 px;
  ar + en; both themes; high contrast; offline). Look at a change before accepting it. Differences
  under 1% are tolerated and *not* rewritten by `--update-snapshots`; delete the file to force one.
  They run in the pinned Playwright image, not in `pnpm e2e`, because other browser builds wrap
  text differently: `pnpm build && pnpm e2e:visual` (needs Docker). Raise the image tag in
  `package.json` and `ci.yml` together with `@playwright/test`.
- `screens`: review images only (1440×900 and 390×844), written to `e2e/screenshots/`.

Everything they show is fixture data from `e2e/mock-api.ts`, not model output. The test image is generated from `e2e/fixtures/storefront.svg` with
`node e2e/fixtures/make-fixture.mjs`.

## Structure

```
src/
  proxy.ts                    locale redirect (`/` → saved choice or /ar); skips /api
  app/[locale]/               root layout: <html lang dir>, fonts, pre-paint prefs script
    (auth)/                   sign-in, sign-up, forgot-password, reset-password, verify-email
    (app)/                    instrument bar + auth gate + capability notice
      page.tsx                workspace (empty stage)
      s/[id]/                 session: stage + reading (plates, interview)
      history/                archive index
      settings/
  components/
    iris/        SVG iris (first paint, header mark, fallback) + lazy three.js hero
    stage/       viewfinder frame + mono meta strip
    workspace/   drop / paste / choose / camera, upload → session hand-off
    session/     stage (regions, pages, exploded view), InspectView (zoom/pan), header, action bar
    plate/       the Plate and its tools (copy, export, speak)
    interview/   Q&A thread and composer (Ask / Agent)
    agent/       agent run state, detent trace, provenance stamp, execution log
    archive/ settings/ auth/ shell/ providers/ ui/
  i18n/          ar.json, en.json, config (dir, path swap), plural/number/date helpers
  lib/api/       types.ts (contract v1 + agent v1.1, hand-written), schema.gen.ts (GENERATED),
                 contract.check.ts (compile-time drift guard), client (CSRF, refresh-once),
                 agent.ts (SSE agent runs), errors
  lib/           prefs (theme/contrast/motion/speech), iris geometry, regions, upload validation
  styles/tokens.css           GENERATED — do not edit
e2e/             Playwright specs, API fake, fixtures, screenshots
```

## Notes on the implementation

- **Auth:** cookie transport; every request sends `X-AVA-Client: web`, unsafe methods add
  `X-AVA-CSRF: 1`. A 401 triggers one shared `POST /auth/refresh` and a single retry;
  a second 401 sends the user to sign-in with `?next=`.
- **Honesty:** BASIC / DEMO stamps on plates and answers; region overlays are drawn only
  from boxes the API returned; the iris enters `analysing` only while a request is in flight.
- **RTL:** logical properties throughout. Image space (overlays, exploded view), the iris
  rotation and the camera preview never mirror. Technical metadata uses Western digits.
- **Motion:** token durations/easings as CSS variables. Reduced motion (OS setting or the
  in-app preference) collapses everything to ≤120 ms fades, freezes the iris and turns the
  exploded view into a flat layer toggle. `cacheComponents` is off on purpose (see `next.config.ts`).
- **Upload → session:** the created session and a local object URL are handed to the session
  route so it renders in the navigation commit; React `<ViewTransition>` morphs the stage image
  and recedes the hero iris into the header mark (no-op in browsers without the View Transitions API).

## API contract types

`types.ts` stays hand-written (readable, documented), but it cannot drift silently:

1. `pnpm gen:api` generates `schema.gen.ts` from the OpenAPI document the API exports.
2. `contract.check.ts` asserts, for every API type the app uses, that the hand-written type
   and the generated schema are mutually assignable. Responses are compared as they arrive on
   the wire (`Wire<T>`: Pydantic always serialises defaulted fields, so nothing is optional);
   request bodies are compared as generated. Any mismatch fails `pnpm typecheck`.
3. `pnpm check:api` fails when `schema.gen.ts` is older than `openapi.json`. CI should run it
   next to `pnpm typecheck` (the workflow lives outside `apps/web` and is not changed here).

Server-Sent Event payloads cannot be described in OpenAPI; their types in `types.ts` are
built from the contract-checked `AgentRun` and `Message`.

## Agent (API v1.1)

The interview composer has two modes: **Ask** (one answer, `POST …/messages`) and **Agent**
(multi-step, tools, `POST …/agent/runs` as `text/event-stream`).

- **Availability:** Agent is disabled, with a short note on how to enable it, while
  `capabilities.agent.mode` is `"unavailable"` (the default until a local model is configured,
  e.g. Ollama with `AVA_AGENT_PROVIDER=ollama`).
- **Permissions:** "Allow changes: tags & title" is off by default and sent as `allow_write`.
- **Client:** `lib/api/agent.ts` starts the run through the shared `request()` (same headers,
  CSRF, cookies, refresh once on 401 before streaming; non-200 envelopes become `ApiError`),
  then parses the stream incrementally (`TextDecoder` streaming, CR/LF/CRLF, keep-alive
  comments ignored) into typed events. `AbortController` cancels.
- **Trace:** while a run is in flight the answer slot shows a vertical *lens-detent* timeline:
  one detent per tool call in Lumen, a localized tool label, a one-line argument summary
  (LTR mono islands), status and duration. Running detents step-rotate 1/7 turn; reduced
  motion shows a still list. The iris (header, action bar) and the stage scan run only while
  the request is in flight. Progress is announced politely, throttled to one line per 1.5 s.
- **Answer:** the final answer becomes a normal machine-voice answer with an
  `AGENT · model · N tools · 3.2 s` stamp and "Show execution log", which loads
  `GET …/agent/runs/{run_id}` (tools, arguments, result previews, errors). Past agent answers
  find their run through `GET …/agent/runs` by `assistant_message_id`. A stored failure shows
  its reason and "Run again". After every run the session is reloaded so new plates, tags
  and titles appear.
- **Tests:** `src/lib/api/agent.test.ts` (parser, chunk boundaries, Arabic split mid-character,
  error envelopes, refresh, abort), `src/components/agent/*.test.*`, and `e2e/agent.spec.ts`,
  which mocks the endpoint with `page.route` returning an SSE body. Tests that must see a run
  *in flight* use `paceAgent` in `e2e/mock-api.ts`, an in-page shim that re-delivers the
  routed body frame by frame.
