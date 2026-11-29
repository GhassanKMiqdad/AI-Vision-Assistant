# Development Roadmap

> Status: **Draft v1.0**. Phases are gated by exit criteria, not by dates. Calendar dates depend on team size and founder decisions (see §7), so durations are indicative only. Founder decisions use the IDs in [`../governance/RISKS_AND_OPEN_DECISIONS.md`](../governance/RISKS_AND_OPEN_DECISIONS.md) (`D-xx`), [`../product/MVP_SCOPE.md`](../product/MVP_SCOPE.md) §6 (`D1`–`D6`), [`../security/SECURITY_AND_PRIVACY.md`](../security/SECURITY_AND_PRIVACY.md) §14 (`S-Dx`) and [`../security/DATA_RETENTION_POLICY.md`](../security/DATA_RETENTION_POLICY.md) §12 (`R-Dx`).

## 1. Phase overview

| Phase | Goal | Exit gate | Indicative duration |
|---|---|---|---|
| **0. Foundation** (this session) | Decided identity, contracts, tokens, architecture and specs; a working vertical slice in `basic` mode with real OCR | §2 exit criteria | Current session |
| **1. MVP hardening** | Every MVP **M** requirement meets its acceptance criteria on web and Android; security and accessibility checklists pass | [`MVP_SCOPE.md`](../product/MVP_SCOPE.md) §5 release criteria | 6–10 weeks |
| **2. Beta** (closed) | Validate with real users (personas P1–P5), including Arabic screen-reader users; enable a live VLM; iOS parity | §4 exit criteria | 6–8 weeks |
| **3. v1.0** (public) | Production deployment with decided legal, retention and hosting; externally tested security | §5 exit criteria | 4–6 weeks after Beta exit |
| **4. Ecosystem** | Future capabilities (MVP_SCOPE §4) added without breaking the v1 contract | Per capability | Ongoing |

## 2. Phase 0: Foundation (this session)

**Purpose:** remove ambiguity, so parallel engineering converges on one product.

| Milestone | Deliverable | Status at time of writing |
|---|---|---|
| M0.1 | Creative direction "Aperture Atlas" | Decided (`docs/design/CREATIVE_DIRECTION.md`) |
| M0.2 | Design tokens with contrast gate, generated CSS and Dart | Present (`packages/design-tokens`). The execution log records all declared pairs passing |
| M0.3 | API contract v1 and AI engine contracts | Present (`API_SPECIFICATION.md`, `ai/ava_ai/contracts.py`) |
| M0.4 | Architecture and ADRs | Present (`SYSTEM_ARCHITECTURE.md`, `TECHNICAL_DECISIONS.md`) |
| M0.5 | Product, design, security and engineering specs | This document set |
| M0.6 | AI engine: measurements, Tesseract `ara+eng` OCR, heuristic document structuring, `basic` mode, optional VLM providers | In progress (parallel workstream) |
| M0.7 | API service: auth, sessions, analyses, messages, export, deletion, rate limits | In progress (parallel workstream) |
| M0.8 | Web app: workspace, session, history, settings in `ar`/`en` | In progress (parallel workstream) |
| M0.9 | Mobile app: capture, session, history, settings | In progress (parallel workstream) |
| M0.10 | Test suites per `TESTING_STRATEGY.md` and CI | In progress |

**Exit criteria (Phase 0):**

1. An end-to-end slice works locally: upload, then `ocr` with real Tesseract output, then `describe` in `basic` mode with an honest stamp, then a question answered in `basic` mode. This is verified by the cross-stack integration test.
2. CI runs lint, the token check and the unit and integration suites.
3. All documents in this set exist and are mutually consistent (no contradictions with the Creative Direction, tokens or API contract).
4. Gaps are recorded honestly: for example, no live VLM, and no Android or iOS device builds verified in the development environment (risks R-01, R-08).

## 3. Phase 1: MVP hardening

| Milestone | Scope | Key acceptance |
|---|---|---|
| M1.1 Contract conformance | OpenAPI export matches `API_SPECIFICATION.md`; clients are generated or mirrored from it; drift fails CI (NFR-MAINT-1) | Contract test green |
| M1.2 Honesty everywhere | Stamps, accessible names and announcements for `basic`/`demo`; no region without a `box` (FR-01.3, FR-01.4, FR-05.9) | ACCEPTANCE_CRITERIA §9 |
| M1.3 Upload hardening | Fixture suite for polyglots, bombs, PDFs and GPS; metadata stripping of originals verified (Security UP-1 to UP-5) | Security §12 items 2 and 6 |
| M1.4 Isolation and auth | Two-user IDOR suite; negative JWT and CSRF tests; per-request user existence check (AU-7) | Security §12 items 1 and 3 |
| M1.5 Web MVP screens | Workspace, Session (Stage and Reading, plates, interview), History, Settings, Sign in and Sign up; all states in the UX spec | ACCEPTANCE_CRITERIA §2–§8; design gate §10 |
| M1.6 Android MVP | Same scope on Android, including camera, TalkBack and 200% text | Same |
| M1.7 Accessibility pass | Automated checks in CI; manual checklist with NVDA (ar/en) and TalkBack (ar) | ACCESSIBILITY_STANDARD §11 |
| M1.8 Motion and iris | State machine on web (SVG first, then lazy WebGL) and mobile (`CustomPainter`); reduced-motion alternatives | MOTION_DESIGN_GUIDELINES §6 |
| M1.9 Performance baseline | Measure NFR-PERF-1 to NFR-PERF-6 on the reference environments; record the results | Report attached to the release ticket |
| M1.10 OCR calibration | Calibrate the 0.60 low-confidence threshold on the Arabic evaluation slice (AI_MODEL_EVALUATION §9) | Flag catches ≥ 80% of lines with CER > 30% (proposed gate) |
| M1.11 Content review | All strings in `ar` and `en`, reviewed by a native Arabic speaker; ICU plurals | No missing keys |
| M1.12 Fonts bundled | Self-hosted or bundled font files (risk R-10) | No runtime font CDN requests |

**Founder input needed during Phase 1:** D-01 (VLM hosting), D2/D-04 (e-mail for password reset), D1 (guest mode), D5 (minimum age, placeholder terms).

## 4. Phase 2: Beta (closed)

| Milestone | Scope |
|---|---|
| M2.1 Live VLM | Deploy a self-hosted VLM that passes the AI_MODEL_EVALUATION §9.2 gates (candidate: Qwen-VL family ~7–9B via Ollama or vLLM), with its licence reviewed and its digest pinned. Run the prompt-injection fixtures and record the results (Security §4.3) |
| M2.2 iOS parity | iOS reaches the same acceptance as Android, including VoiceOver in Arabic |
| M2.3 Staging deployment | Single-node `docker compose` on the chosen host (D-05); encrypted volumes and backups; model server on a private network (AI-5) |
| M2.4 Beta cohort | 30–50 invited users covering P1–P5, including at least 5 daily screen-reader users who read Arabic |
| M2.5 Research | Moderated usability tests (PRODUCT_VISION §8 measures); validate or revise the personas |
| M2.6 Should items | Exploded View, zoom and pan, share-into-app, native PDF text layer, haptics toggle, password reset (if D-04 is decided) |
| M2.7 Full-account export | `GET /me/export` (Retention §6) |
| M2.8 Async readiness | If VLM latency requires it: a job queue with `pending`/`processing` (ADR-005, risk R-05), introduced as API v1.1 additively |
| M2.9 Shared rate limiter | Required before any second API replica (risk R-06) |

**Exit criteria (Phase 2):**

- Usability targets in PRODUCT_VISION §8 are met, or misses are explicitly accepted.
- There are no open accessibility blockers from user testing.
- No critical or high defects remain open.
- Retention values (R-D2 to R-D5) are decided.

## 5. Phase 3: v1.0 (public)

| Milestone | Scope |
|---|---|
| M3.1 Legal | Jurisdiction decided (S-D1/R-D1); privacy policy and terms published; DPIA if required; trademark clearance (D-06) |
| M3.2 Security assurance | External penetration test with findings remediated; OWASP ASVS L1 (and L2 for auth) self-verification recorded (NFR-SEC-7) |
| M3.3 Production hardening | TLS, HSTS, network egress policy, backups with tested restore and a deletion journal (Retention §5), monitoring and alerting, incident-response and breach-notification runbook |
| M3.4 Load testing | k6 against staging; confirm rate limits and provider concurrency |
| M3.5 MFA | TOTP-based MFA (free; no SMS) |
| M3.6 Store releases | Google Play and App Store submissions; store privacy labels consistent with this documentation |
| M3.7 SLO | Availability SLO decided (NFR-REL-3) and monitored |

## 6. Phase 4: Ecosystem

Each item is architected in MVP_SCOPE §4 and SYSTEM_ARCHITECTURE §6. Each needs its own spec, threat-model update and acceptance criteria before it is built.

| Order (proposed) | Capability | Precondition |
|---|---|---|
| 1 | Async job queue (if not done in Beta) | Self-hosted queue; idempotency keys |
| 2 | Object detector provider (`source: "detector"`) | Licence-clean detector (ADR-010); grounding gate in AI_MODEL_EVALUATION §9.2 |
| 3 | Collections and folders | IA update; migration from tags |
| 4 | Charts understanding (`kind: "chart"`) | Evaluation slice for charts; result schema |
| 5 | Continuous camera analysis | Streaming contract; on-device or low-latency model; battery budget; consent copy |
| 6 | Offline and on-device models | Per-platform packaging; local deletion guarantees |
| 7 | Sharing | Legal review; share tokens with revocation and expiry; abuse handling (S-D4) |

## 7. Dependencies on founder decisions

| Decision | Blocks |
|---|---|
| D-01 VLM hosting (GPU) | M2.1, and therefore live describe and visual Q&A in Beta |
| D-04 / D2 E-mail provider | Password reset (FR-06.7), e-mail verification, inactive-account notices |
| D-05 Hosting and budget | M2.3 and everything after |
| D-03 / R-D1 Jurisdiction and retention | Beta exit (retention values), M3.1 |
| D-06 Trademark | M3.1, M3.6 |
| D-02 Software licence | Public release of source, if intended |
| D1 Guest mode | API change, if chosen (Phase 1 or 2) |

## 8. Assumptions

- A1. A small team (2–4 engineers plus design) works across web, mobile and backend. The durations scale with team size.
- A2. Android precedes iOS for the MVP (MVP_SCOPE A2).
- A3. Beta runs on a single region and node. Scale-out is a v1.0 or later concern.
