# Redesign: before / after

- **Before** images were captured at commit `23764ef`, before the UI/UX redesign.
  - Web: Playwright screens from `apps/web/e2e/screens.spec.ts`.
  - Mobile: Flutter goldens from `apps/mobile/test/goldens/`.
- **After** images are produced by the same specs and goldens, from the same **fixture data** (the mocked API in `apps/web/e2e/mock-api.ts`, and `apps/mobile/test/support/fixtures.dart`, including the synthetic still-life image).

**Fixture data, not real analyses:** all text, plates and answers shown in these images come from test fixtures; no model produced them.

## Where to look

| Screen | Before | After |
|---|---|---|
| Web home, phone, Arabic | [before](before/web/mobile-ar-workspace.png) | [after](after/web/mobile-ar-workspace.png) |
| Web session, desktop, English | [before](before/web/desktop-en-session.png) | [after](after/web/desktop-en-session.png) |
| Mobile home, Arabic | [before](before/mobile/workspace_ar_obsidian.png) | [after](after/mobile/app_home_ar_360.png) |
| Mobile session, Arabic | [before](before/mobile/session_ar_obsidian.png) | [after](after/mobile/session_ar_obsidian.png) |
| Mobile history, Arabic | [before](before/mobile/archive_ar_paper.png) | [after](after/mobile/archive_ar_paper.png) |
