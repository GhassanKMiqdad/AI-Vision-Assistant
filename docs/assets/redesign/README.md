# Redesign: before / after

- **Before** images were captured at commit `23764ef`, before the UI/UX redesign.
  - Web: Playwright screens from `apps/web/e2e/screens.spec.ts`.
  - Mobile: Flutter goldens from `apps/mobile/test/goldens/`.
- **After** images are produced by the same specs and goldens, from the same **fixture data** (the mocked API in `apps/web/e2e/mock-api.ts`, and `apps/mobile/test/support/fixtures.dart`, including the synthetic still-life image).

**Fixture data, not real analyses:** all text, plates and answers shown in these images come from test fixtures; no model produced them.
