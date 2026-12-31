# Product Vision

> Status: **Draft v1.0** (product intent). Visual identity: [`../design/CREATIVE_DIRECTION.md`](../design/CREATIVE_DIRECTION.md). API contract: [`../architecture/API_SPECIFICATION.md`](../architecture/API_SPECIFICATION.md). If this document conflicts with either, they win and this document is corrected.

**AI Vision Assistant**: SEE. UNDERSTAND. EXPLORE. · «انظر. افهم. استكشف.»

## 1. The problem

People constantly hold images they need to understand: a photographed contract, a lecture slide, a medicine box, a street sign in an unfamiliar script, a scanned archive page, a photo of a plant. Today they move between several tools, such as a scanner app for text, a translator, a general chatbot and a screen reader. Each tool hides what it actually looked at, and many of them quietly send private images to paid third parties.

Arabic speakers are underserved in particular. OCR for Arabic is weaker than for English, Arabic UI is often a mirrored afterthought, and screen-reader support for Arabic content in apps is inconsistent.

## 2. Vision statement

> An Arabic-first visual assistant that shows its work. You give it an image or document; it tells you what it saw, reads the text, answers your questions about it, and is always honest about which machine (if any) produced each answer.

## 3. Who it is for

A general-purpose assistant for anyone who needs to understand an image, with accessibility built in from day one rather than added later. It is **not** a dedicated blind-user product, but it must be fully usable by blind and low-vision people with screen readers, large text and speech output. See [`USER_PERSONAS.md`](./USER_PERSONAS.md).

Primary segments for the MVP:

1. Arabic-speaking students and knowledge workers who handle photographed text and documents.
2. Field professionals who capture receipts, delivery notes and forms in mixed Arabic and English.
3. Low-vision users who need images and printed text read to them.
4. Researchers and analysts who need traceable, exportable readings of visual sources.
5. Curious everyday users who want to know "what is this?"

## 4. Product principles

These are ordered. When two principles conflict, the earlier one wins.

1. **Honest by construction.** Every result carries provenance (provider, model, mode). If no model ran, the product says so (`basic`), and illustrative data is labelled `demo` and never mixed with real results. We never draw a region the model did not return. This principle is enforced in the contract (`ProviderRef.mode`), not just in copy.
2. **Private by default.** Images may contain private information. We strip EXIF/GPS metadata from stored derivatives, never train on user content without explicit consent, and let the user delete any session or the whole account, including the files.
3. **Accessible from day one.** WCAG 2.2 AA is a release gate, not a backlog item. Arabic screen-reader use is a primary scenario.
4. **Arabic is the default, not a translation.** `ar` is the default locale, RTL is the primary layout, and Arabic typography follows its own rules.
5. **Free-first.** The default stack uses no paid services: self-hosted models (e.g. Qwen-VL family via Ollama or vLLM, as candidates) and Tesseract OCR (`ara+eng`). Anything paid sits behind the provider abstraction and is off by default.
6. **Perception made visible.** The machine's perception is the subject of the interface: framing, regions, layers and plates (see Creative Direction §1).
7. **Replaceable models.** Business logic depends only on `ava_ai.contracts`. Models change; the product contract does not.

## 5. What the product does (MVP)

| Module | Capability | Backed by |
|---|---|---|
| 01 Image Understanding | Describe an image: a summary ("reading"), objects, tags, measurements and quality | `POST /sessions/{id}/analyses` `kind=describe` |
| 02 Visual Conversation | Ask follow-up questions about the image, grounded in the latest analysis | `POST /sessions/{id}/messages` |
| 03 OCR & Document Intelligence | Extract Arabic/English text in reading order; structure documents into typed fields | `kind=ocr`, `kind=document` |
| 04 Visual History | A searchable, pinnable, taggable index of sessions; per-session export and deletion | `GET/PATCH/DELETE /sessions` |
| 05 Accessibility | Screen-reader-first semantics, text scaling, high contrast, reduced motion, speech output | Client-side, across all modules |

Future capabilities (architected, not built): continuous camera analysis, object localisation with a dedicated detector, chart understanding, collections/folders, sharing, offline on-device models and an asynchronous job queue. See [`MVP_SCOPE.md`](./MVP_SCOPE.md) §4.

## 6. What it is not

- Not a medical, legal or safety device. It must not be relied on to read medication dosages, legal obligations or hazard warnings without human verification, and the product says so where relevant.
- Not a surveillance or face-identification tool. It does not identify people by face (see [`../security/SECURITY_AND_PRIVACY.md`](../security/SECURITY_AND_PRIVACY.md) §8).
- Not a chat app with an image attachment. The image and its plates are the primary object; the conversation is annotation.
- Not a social product in the MVP. There is no sharing, no public links and no feed.

## 7. Differentiation

| Typical AI image app | AI Vision Assistant |
|---|---|
| Hides what the model saw behind a chat bubble | Shows regions, text blocks and layers (Exploded View) separately from the photo |
| Always answers, even without a capable model | Declares `basic`/`demo`/`unavailable` modes, visibly and to screen readers |
| English-first UI, Arabic bolted on | Arabic default, RTL-first composition, Arabic typographic rules |
| Paid cloud APIs by default | Free self-hosted stack by default; paid providers opt-in |
| Generic gradient or glass aesthetic | "Aperture Atlas": an optical instrument that writes atlas plates |

## 8. Success measures (targets, to be validated in Beta)

| Measure | Target | Notes |
|---|---|---|
| Task success: "extract the text from this Arabic document" | ≥ 85% of beta participants unaided | Moderated usability test |
| Screen-reader task success (TalkBack/VoiceOver, Arabic) | ≥ 80% on core flows | With participants who use screen readers daily |
| Honesty comprehension | ≥ 90% correctly identify whether an answer came from a model | Ask after showing a BASIC result |
| Time from file drop to first plate (`basic` mode) | p95 ≤ 3 s | Reference hardware, see PRD NFR-PERF |
| Week-4 retention of beta users | ≥ 30% | Indicative; requires opt-in analytics decision |
| Paid-service spend in the default configuration | 0 | Free-first policy |

## 9. Assumptions

- A1. The MVP requires an account to create sessions (the v1 API has no anonymous session resource). Guest mode is a founder decision (see [`MVP_SCOPE.md`](./MVP_SCOPE.md) §6).
- A2. Self-hosted vision-language models are an operator choice. Where none is configured, the product still works in `basic` mode, so the vision feature set depends on deployment.
- A3. The initial market is Arabic-speaking (Gulf and Levant first) with English as the second language. Legal jurisdiction is undecided.
- A4. Product analytics are off unless the founder approves a privacy-preserving, opt-in approach.
