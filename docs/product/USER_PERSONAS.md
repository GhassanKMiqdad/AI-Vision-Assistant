# User Personas

> Status: **Draft v1.0**. These are proto-personas built from domain knowledge, not from completed research, and must be validated with interviews during Beta (see [`../engineering/DEVELOPMENT_ROADMAP.md`](../engineering/DEVELOPMENT_ROADMAP.md) Phase 2). Names are fictional.

Each persona lists the modules they rely on, their constraints, and the specific product decisions they justify.

---

## P1. Layla Al-Harbi (ليلى الحربي), Arabic-speaking university student

- **Age / place:** 20, second-year pharmacy student, Riyadh.
- **Devices:** mid-range Android phone (main device); shared family laptop with Chrome for assignments.
- **Languages:** Arabic native; reads English technical terms; writes questions in Arabic, often mixing in English terms ("ما هو الـ mechanism هنا؟").
- **Context:** photographs lecture slides, whiteboards, textbook pages (Arabic and English) and printed past papers. Lighting in lecture halls is uneven and she often shoots at an angle.
- **Goals:**
  - Turn a slide photo into copyable text for her notes.
  - Ask "explain this diagram" in Arabic and get the answer in Arabic.
  - Find "that slide from the pharmacology lecture" two weeks later.
- **Frustrations:** Arabic OCR that reverses word order or breaks ligatures; apps whose Arabic UI is half-translated; free tiers that suddenly need payment.
- **Modules:** 03 OCR, 02 Conversation, 04 History (search, tags), 01 Describe.
- **Design implications:**
  - Arabic default locale; mixed-script input in the question field must keep correct bidi order.
  - Low-confidence OCR must be visible per block, not hidden in an average (FR-03.4).
  - Tags and full-text search in History (FR-04.3).
  - Tesseract handles printed text; **handwriting is a known weak point** and must be presented as such.
- **Quote:** «أبغى النص من الشريحة يطلع صح، مو مقلوب.» ("I just want the text from the slide to come out right, not reversed.")

---

## P2. Omar Haddad (عمر حداد), field professional handling documents

- **Age / place:** 38, logistics coordinator for a distribution company, Amman; frequent site visits.
- **Devices:** iPhone (work-issued); company Windows laptop with Edge.
- **Languages:** Arabic and English; documents are mixed: Arabic letterheads, English item lists, numbers in both Western and Arabic-Indic digits.
- **Context:** photographs invoices, delivery notes, receipts and occasionally ID cards in warehouses with poor light, often on unstable mobile data.
- **Goals:**
  - Extract key fields (date, amount, reference number, phone) to type into the company system.
  - Export a reading as text or JSON to attach to a report.
  - Delete sensitive documents after use.
- **Frustrations:** apps that upload to unknown servers; losing a capture when the network drops; having to retype numbers.
- **Modules:** 03 Document Intelligence (fields), 04 History (export, delete), 01 Describe (rarely).
- **Design implications:**
  - Typed fields (`date`, `amount`, `phone`…) with per-field confidence and one-tap copy (FR-03.6).
  - Captures survive a failed upload and can be retried (FR-00.9). Offline analysis is not in the MVP.
  - Clear deletion with cascading file removal (FR-04.6). ID cards make privacy copy essential.
  - Low-light quality warnings (FR-01.6).
- **Quote:** "If I have to check every number anyway, at least show me which ones it wasn't sure about."

---

## P3. Huda Mansour (هدى منصور), low-vision user

- **Age / place:** 54, retired secondary-school teacher, Cairo. Diabetic retinopathy; reads large print with difficulty and uses TalkBack for most phone tasks.
- **Devices:** Samsung Android phone with TalkBack, system font size at maximum and high-contrast text on. Uses Google speech services with an Arabic voice.
- **Languages:** Arabic only (Egyptian dialect spoken; reads Modern Standard Arabic).
- **Context:** wants to know what is in a letter from the bank, what a food package says, and which button on a new appliance does what. Her son set up the app for her.
- **Goals:**
  - Point the camera, capture, and hear the text read in Arabic.
  - Ask "what is the expiry date?" and get a short spoken answer.
  - Never be unsure whether the answer came from a real reading.
- **Frustrations:** unlabelled buttons ("button, button, button"); English labels read by an Arabic voice; apps that auto-play speech over TalkBack; animations that move focus.
- **Modules:** 05 Accessibility (all), 03 OCR, 02 Conversation, 01 Describe.
- **Design implications:**
  - Every control has an Arabic accessible name; the reading order follows RTL.
  - When a screen reader is active, in-app speech does not auto-play over it (ACCESSIBILITY_STANDARD §7).
  - BASIC/DEMO honesty is announced in words, not conveyed by a visual stamp alone (ACCESSIBILITY_STANDARD §9).
  - Layout must hold at 200% text and with Android high-contrast text.
  - **Safety boundary:** for medicine labels, the product shows a caution to verify dosage with a pharmacist. It is not a medical device.
- **Quote:** «عايزة أعرف الجواب ده من مين قبل ما أفتحه.» ("I want to know who this letter is from before I open it.")

---

## P4. Nadia Rahman (نادية رحمن), researcher / analyst

- **Age / place:** 31, policy researcher at a think-tank, Doha; bilingual Arabic/English.
- **Devices:** MacBook with Safari and Firefox; occasionally an iPad.
- **Context:** works with scanned archival documents, screenshots of reports, photographs of signage for field studies, and published charts.
- **Goals:**
  - Know exactly which model produced a reading, and when, so it can be cited or discarded.
  - Export structured JSON for her own analysis.
  - Compare the extracted text against the source region by region.
- **Frustrations:** AI tools that paraphrase without saying what they read; outputs that change silently between versions; no way to tell OCR from model guesses.
- **Modules:** 03 OCR & Document, 01 Describe, 04 History (export JSON, tags), 02 Conversation.
- **Design implications:**
  - ProvenanceStamp on every plate and answer (provider, model, mode, time, duration).
  - Annotation ↔ region linking and the Exploded View's Text layer to audit OCR.
  - JSON export mirrors the API `Analysis` shape (FR-04.5).
  - **Chart understanding is future scope.** The MVP describes charts only generically through the VLM and must not imply data extraction.
- **Quote:** "I don't need it to be perfect. I need it to tell me what it actually read."

---

## P5. Daniel Okafor, curious everyday user

- **Age / place:** 27, English-speaking software tester living in Dubai; learning basic Arabic.
- **Devices:** iPhone; personal Linux laptop with Firefox.
- **Context:** photographs menus, street signs, plants, a strange part from his car, a museum label.
- **Goals:**
  - "What is this?" with a quick, readable answer.
  - Ask in English about an image containing Arabic text.
  - Switch the interface to English once and have it remembered.
- **Frustrations:** paywalls after three uses; slow apps with long intro animations; being told an answer confidently when it is a guess.
- **Modules:** 01 Describe, 02 Conversation, 04 History (light use).
- **Design implications:**
  - Language switch is reachable from the first screen and persisted (`PATCH /me` `locale`).
  - Animations never block input (MOTION_DESIGN_GUIDELINES §1).
  - The interface language and the analysis language are independent: an English question about Arabic text is valid (FR-02.4).
  - Translation is not a dedicated MVP feature. Answers may translate via the VLM, and the product does not claim translation accuracy.
- **Quote:** "Just tell me what it is. And if you're guessing, say so."

---

## Persona-to-requirement coverage

| Requirement area | P1 | P2 | P3 | P4 | P5 |
|---|---|---|---|---|---|
| Arabic OCR quality and confidence display | ● | ● | ● | ● | ○ |
| Document fields and export | ○ | ● | ○ | ● | – |
| Visual conversation | ● | ○ | ● | ○ | ● |
| Screen reader / speech / scaling | ○ | – | ● | – | – |
| Provenance and honesty modes | ○ | ● | ● | ● | ● |
| History search, tags, pin | ● | ● | ○ | ● | ○ |
| Deletion and privacy | ○ | ● | ○ | ● | ○ |

● primary · ○ secondary · – not relevant

## Assumptions

- A1. Persona attributes (devices, dialects, assistive technology) are informed estimates, not research findings.
- A2. At least one round of moderated testing with Arabic screen-reader users is planned before v1.0.
- A3. Handwriting OCR is out of scope for quality claims in the MVP because the Tesseract baseline is not designed for it.
