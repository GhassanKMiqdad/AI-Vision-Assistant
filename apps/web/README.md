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
| `pnpm e2e`       | Playwright: builds, starts on :3100, runs flow + axe + screenshot specs      |
| `pnpm tokens`    | Regenerates `src/styles/tokens.css` from `packages/design-tokens/tokens.json` |

`pnpm e2e` builds first; set `E2E_SKIP_BUILD=1` to reuse an existing build. It uses the
preinstalled Chromium at `/opt/pw-browsers/chromium` (override with `PW_CHROMIUM`).
Screenshots (1440×900 and 390×844, both locales, `deviceScaleFactor: 1`) are written to
`e2e/screenshots/`. The test image is generated from `e2e/fixtures/storefront.svg` with
`node e2e/fixtures/make-fixture.mjs`.

## Structure

```
src/
  proxy.ts                    locale redirect (`/` → saved choice or /ar); skips /api
  app/[locale]/               root layout: <html lang dir>, fonts, pre-paint prefs script
    (auth)/sign-in, sign-up   editorial split screen
    (app)/                    instrument bar + auth gate + capability notice
      page.tsx                workspace (empty stage)
      s/[id]/                 session: stage + reading (plates, interview)
      history/                archive index
      settings/
  components/
    iris/        SVG iris (first paint, header mark, fallback) + lazy three.js hero
    stage/       viewfinder frame + mono meta strip
    workspace/   drop / paste / choose / camera, upload → session hand-off
    session/     stage (regions, ink leader, exploded view), header, action bar
    plate/       the Plate and its tools (copy, export, speak)
    interview/   Q&A thread and composer
    archive/ settings/ auth/ shell/ providers/ ui/
  i18n/          ar.json, en.json, config (dir, path swap), plural/number/date helpers
  lib/api/       types.ts (contract v1, hand-written), client (CSRF, refresh-once), errors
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
