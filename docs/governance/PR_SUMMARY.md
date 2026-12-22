# PR summary: engineering remediation and UI/UX evolution

Ready to paste when a pull request is wanted. **No PR has been opened and nothing has been pushed.**

**Title:** Engineering remediation (R01–R08) and full web/mobile redesign

## What changes for users

- **Home:** three clear ways in (take a photo, choose an image, choose a document), on screen without scrolling on a 360×800 phone.
- **Documents:** pages can be browsed, boxes belong to their page, and the app states which pages a model saw and which were only read.
- **Inspect mode:** zoom and pan with boxes that stay on the image.
- **Accounts:** password reset and e-mail verification, offered only when the server can send mail.
- **Offline start (mobile):** the sign-in is kept and can be retried.
- **Privacy:** switching accounts on one phone leaves nothing of the previous account behind.
- **Agent:** tool-using agent with permissions, a live trace and an execution log.

## What changes for operators

- `/api/v1/ready` for health checks; `/health` is liveness only.
- `AVA_TRUST_PROXY_HEADERS=true` now **requires** `AVA_TRUSTED_PROXIES`.
- One worker by default (`WEB_CONCURRENCY=1`), because rate limits are in-process.
- Production refuses a live vision model until `AVA_ALLOW_SYNC_VISION_IN_PROD=true`.
- Mail settings (`AVA_MAIL_*`, `AVA_SMTP_*`, `AVA_PUBLIC_WEB_URL`).
- Database migrations 0002–0005; all are reversible.

## How to review

1. [`REMEDIATION_LOG.md`](REMEDIATION_LOG.md): each finding with its fix, its test and the final results.
2. [`docs/assets/redesign`](../assets/redesign/README.md): before/after images.
3. Commits are grouped by finding or phase and can be read in order.

## Risks

- The web and mobile diffs are large. The regression tests above are the safety net.
- Visual baselines were made in one container; CI fonts may differ slightly (1% tolerance on web).
- Analyses run inside the request. That suits a private deployment; public use needs background jobs.

## Needed from outside the repository

| Input | Unblocks |
|---|---|
| Permission to push | The first CI run of this work |
| RAM/GPU of the machine for the local model | Model choice; live vision and agent evaluation |
| SMTP account and sender domain | Password reset and verification in production |
| Android SDK / Xcode, signing keys, Apple account | Native builds and store releases |
| Physical phones | Camera, speech, VoiceOver and TalkBack checks |
| Hosting and domain, licence, retention periods | Production launch (D-02, D-03, D-05) |
