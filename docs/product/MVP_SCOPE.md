# MVP Scope

> Status: **Draft v1.0**. This defines what "MVP" means for release decisions. Requirement detail: [`PRODUCT_REQUIREMENTS_DOCUMENT.md`](./PRODUCT_REQUIREMENTS_DOCUMENT.md). Gates: [`../engineering/ACCEPTANCE_CRITERIA.md`](../engineering/ACCEPTANCE_CRITERIA.md).

## 1. MVP goal

Ship a free-to-run, Arabic-first assistant on web, Android and iOS where a signed-in user can describe an image, read Arabic/English text, structure a document, ask follow-up questions, and manage and delete their history, with honest provenance and WCAG 2.2 AA accessibility.

## 2. In scope

| Module | Included | Key requirements |
|---|---|---|
| 00 Foundation | Locale `ar` default + `en`, RTL/LTR; capabilities-driven UI; upload by picker / drag-drop / paste / camera / library; client and server validation; EXIF stripping; themes incl. high contrast; error mapping | FR-00.1 to FR-00.13 |
| 01 Image Understanding | `describe` plates, measurements, quality warnings, region linking (only for returned boxes), provenance and modes, re-analysis, failed-plate retry | FR-01.1 to FR-01.9, FR-01.11, FR-01.13 (first page) |
| 02 Visual Conversation | Interview thread, grounded answers, answer language switch, basic-mode honesty, failure persistence, read aloud, copy | FR-02.1 to FR-02.6, FR-02.8, FR-02.9 |
| 03 OCR & Document Intelligence | `ocr` and `document` kinds, per-block direction and confidence, copy, PDF ≤ 10 pages, OCR-unavailable handling | FR-03.1 to FR-03.7, FR-03.9 to FR-03.11 |
| 04 Visual History | List, cursor paging, search, pin/tag filters, rename/pin/tag, export txt/md/json, delete with cascade, deep links | FR-04.1 to FR-04.8 |
| 05 Accessibility | Semantics, names, keyboard, focus, 200% text, high contrast, reduced motion, speech output, announcements, honesty in accessible names, targets, shortcuts toggle, gesture alternatives | FR-05.1 to FR-05.11, FR-05.13, FR-05.14 |
| 06 Account & Privacy | Register, sign in/out, refresh, edit profile, delete account, privacy summary, no content in telemetry | FR-06.1 to FR-06.6, FR-06.9, FR-06.10 |

**Should (may slip to Beta with founder approval):** FR-00.4 share-into-app, FR-01.10 Exploded View, FR-01.12 zoom/pan, FR-03.8 native PDF text layer, FR-05.12 haptics toggle, FR-06.7 password reset.

**Could:** FR-01.13 PDF paging, FR-02.7 suggested questions, FR-06.8 e-mail verification.

## 3. Out of scope

See PRD §4. In short: live camera analysis, detector, charts, collections, sharing, offline models, async jobs, face identification, translation feature, bulk operations, full-account export endpoint, payments, SSO/MFA.

## 4. Future capabilities: architected, not built

These are deliberately **not built** in the MVP. The table records what already exists in the contract or architecture so they can be added without breaking v1 clients.

| Capability | Existing hook (today) | What it will need | Design hook |
|---|---|---|---|
| **Continuous camera analysis** | Provider abstraction (`AnalysisEngine`); iris state machine already models `analysing` | Streaming endpoint (WebSocket or chunked) or on-device model; frame sampling; battery and thermal budget; new consent copy | Viewfinder brackets are already the live-frame language; iris `analysing` can loop |
| **Object localisation (detector)** | `capabilities.detection` (usually `unavailable`); `DetectedObject.source: "detector"`; normalised `Box` | A self-hosted detector provider (candidate families evaluated at the time); a merge policy for VLM and detector objects | RegionOverlay already distinguishes sources; the Perception layer of Exploded View |
| **Charts understanding** | `AnalysisKind` is an enum, so a new kind is additive | `kind: "chart"`, a result schema for series/axes, an evaluation set | A new plate type reusing Annotation for data points |
| **Collections / folders** | `tags[]`, `pinned` on sessions | A `collections` resource, many-to-many with sessions, and IA additions | History index gains a collection facet |
| **Sharing** | None (deliberately) | Share tokens, per-share revocation, expiry, a read-only renderer, abuse handling, legal review | ProvenanceStamp must travel with shared plates |
| **Offline / on-device models** | Provider abstraction; `ProviderRef.provider` is free-form (e.g. `"on_device"`) | Model packaging per platform, a local store, a sync and conflict model, a local deletion guarantee | Honesty modes unchanged; provenance reads e.g. `ON-DEVICE · model · LIVE` |
| **Async job queue** | `Analysis.status` reserves `pending`/`processing`; `completed_at` and `duration_ms` are nullable | Queue (free self-hosted), worker, polling or push, idempotency keys | Iris `analysing` already decoupled from request lifetime; the UI must survive navigation |

## 5. Release criteria (MVP → Beta)

All of the following must be true. Evidence is attached to the release ticket.

1. **Functional:** every **M** requirement passes its Given/When/Then in ACCEPTANCE_CRITERIA, on web plus at least one mobile platform, with the second platform at no more than one open P1 defect.
2. **Honesty:** automated tests prove that no `live` stamp is shown for `basic`/`demo` results and that no region is drawn without a returned `box`.
3. **Accessibility:** zero critical or serious axe-core violations on all web routes in both locales and all four themes. The manual checklist (ACCESSIBILITY_STANDARD §11) has been executed with TalkBack (ar), VoiceOver iOS (ar), NVDA (ar + en), and findings are triaged with no open blockers.
4. **Security:** the SECURITY_AND_PRIVACY §12 pre-beta checklist is complete. There are no open high or critical dependency advisories without a documented exception. Secret scanning is clean.
5. **Privacy:** EXIF/GPS stripping is verified with fixture images containing GPS. Session and account deletion are verified to remove database rows and files (an automated test checks the storage path afterwards).
6. **Performance:** NFR-PERF-1/2/4 are measured and recorded on the reference environments. Misses need founder sign-off.
7. **Free-first:** the default `docker compose` (or equivalent) runs with no paid credentials.
8. **Design quality gate:** all ten criteria in ACCEPTANCE_CRITERIA §10 are passed for every MVP screen, signed off by design.
9. **Content:** all strings exist in `ar` and `en` and have been reviewed by a native Arabic speaker.

## 6. Open decisions (founder)

| # | Decision | Default if undecided |
|---|---|---|
| D1 | Guest mode (try without an account)? Needs an API change for anonymous, short-lived sessions | No guest mode |
| D2 | Password reset delivery (self-hosted SMTP vs free-tier transactional e-mail) | Ship without it; manual support reset |
| D3 | Which VLM to set as the default candidate for the reference deployment | Qwen-VL family ~7B via Ollama, subject to licence review |
| D4 | Whether any hosted (paid or third-party) provider may be enabled in the official deployment | No |
| D5 | Minimum user age and terms of service | 16+ placeholder, pending legal review |
| D6 | Whether to show the medicine caution always or only on detected labels (USER_JOURNEYS A2) | Always, low emphasis |

## 7. Assumptions

- A1. One deployment region for Beta.
- A2. Mobile parity: Android is the first mobile platform to reach release criteria, because the Arabic TalkBack persona (P3) depends on it. iOS follows within the same Beta.
- A3. VLM licences are reviewed before any model is named as the default (some Qwen-VL releases carry different licences by size).
