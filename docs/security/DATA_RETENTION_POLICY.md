# Data Retention Policy

> Status: **Draft v1.0, not legally reviewed.** This document defines target retention and deletion behaviour for the product. Items marked **[DECISION]** need a founder and/or legal decision before public launch. Values shown next to them are **proposed defaults**, not commitments. Applicable law (e.g. GDPR, Saudi PDPL, UAE PDPL, Egypt PDPL) depends on the undecided jurisdiction and target markets ([`SECURITY_AND_PRIVACY.md`](./SECURITY_AND_PRIVACY.md) S-D1).

## 1. Principles

1. **Keep content only as long as the user wants it.** Sessions persist until the user deletes them or their account, subject to the inactive-account rule (§7).
2. **Deletion is real.** User-initiated deletion is a hard delete of database rows and stored files at request time, not a soft-delete flag.
3. **Minimise operational data.** Logs never contain content (Security §7) and are kept for short, fixed periods.
4. **No training by default.** Consent for training is off, and no training pipeline exists in the MVP.
5. **Be honest about backups.** Deleted data can persist in encrypted backups until they expire, and we say so.

## 2. Data categories

| # | Category | Examples | Personal data? | Store |
|---|---|---|---|---|
| C1 | Account | E-mail, display name, locale, `created_at` | Yes | PostgreSQL |
| C2 | Credentials | Argon2id password hash | Yes (credential) | PostgreSQL |
| C3 | Auth tokens | Refresh-token hashes and family IDs, expiry, revocation state | Yes (pseudonymous) | PostgreSQL |
| C4 | Uploaded originals | The file as uploaded (JPEG, PNG, WebP, PDF) | Potentially special-category (IDs, health, faces) | File storage |
| C5 | Derivatives | Preview (≤ 2048 px, metadata stripped), rasterised PDF pages | As C4 | File storage |
| C6 | Session metadata | Title, tags, pinned, `sha256`, dimensions, counts, timestamps | Yes | PostgreSQL |
| C7 | Analyses | Summary, objects, OCR text, document fields, measurements, provenance | As C4 | PostgreSQL |
| C8 | Messages | Questions and answers, provenance, errors | Yes | PostgreSQL |
| C9 | Exports | Generated txt, md or json files | As C7/C8 | **Not stored.** Generated on request and streamed |
| C10 | Application logs | Request metadata per Security §7 (no content) | Pseudonymous | Log sink |
| C11 | Security audit log | Auth events, IP, user agent, result | Yes | Log sink (separate stream) |
| C12 | Rate-limit counters | Keyed by IP or user, short windows | Pseudonymous | In-memory or shared store |
| C13 | Backups | Database dumps and file-storage snapshots | Contains all of the above | Backup storage |
| C14 | Provider-side data | Inputs sent to AI providers | As C4 | Self-hosted: transient in provider memory. Remote provider: governed by that provider's terms |
| C15 | Client-side data | Web HTTP cache (`private, max-age=300`), mobile image cache, secure-storage refresh token, local preferences | Yes | User's device |

## 3. Retention schedule

| Category | Default retention | Trigger for deletion | Notes |
|---|---|---|---|
| C1 Account | While the account is active | Account deletion (`DELETE /me`); inactive-account rule (§7) | |
| C2 Credentials | While the account is active | Account deletion; replaced on password change | Old hashes are not kept |
| C3 Auth tokens | Until expiry (30 days) or revocation, then purged within **7 days** | Expiry, rotation, logout, family revocation, account deletion | Purge job (target) |
| C4/C5 Files | Until the session is deleted | Session deletion; account deletion | Removed in the same operation as the DB rows (Security ST-6) |
| C6/C7/C8 Session data | Until the session is deleted | Session deletion; account deletion | `ON DELETE CASCADE` |
| C9 Exports | Not retained | – | Streamed with `Content-Disposition: attachment` |
| C10 Application logs | **30 days** [DECISION] | Age-out | No content by policy |
| C11 Security audit log | **90 days** [DECISION] | Age-out | IP addresses retained only here and only for this period |
| C12 Rate-limit counters | Window length (≤ 1 hour) | Window expiry | |
| C13 Backups | **Rolling 14 days** [DECISION] | Age-out | See §5 |
| C14 Provider data (self-hosted) | Not persisted by design | End of request | Operators must not enable request logging that stores prompts or images on model servers |
| C14 Provider data (remote, if enabled) | Per provider terms [DECISION] | – | Requires review before enabling (Security AI-4) |
| C15 Client data | Web cache ≤ 5 min; mobile image cache until sign-out or eviction; preferences until changed | Sign-out clears the token and caches; account deletion clears everything on that device | Other signed-in devices clear on their next refresh failure |

## 4. Deletion semantics

### 4.1 Delete a session (`DELETE /sessions/{id}` → 204)

1. Ownership is verified (otherwise 404).
2. In one transaction: delete the session row, cascading to analyses and messages.
3. Delete all files for the session (original, preview, rasterised pages). If a file deletion fails, the reference is queued for a reconciling sweeper (target: retried within 1 hour), and the API still returns 204 because the content is no longer reachable through the product.
4. The client removes the session from local state and caches.
5. **Not reversible.** There is no trash or undo. The UI says so (Interaction §10).

### 4.2 Delete the account (`DELETE /me` → 204)

1. Delete all of the user's sessions as in §4.1, then the account row and credentials, and revoke all refresh-token families.
2. Access tokens already issued stop working immediately once per-request user checks are implemented (Security AU-7). Until then they stop within at most 15 minutes, and no data is reachable because the rows are gone.
3. The security audit log keeps the deletion event with the `user_id` (UUID only) for the C11 retention period, as evidence that deletion happened. **[DECISION]** whether this is permitted under the chosen jurisdiction.
4. The e-mail address may be re-registered immediately as a new, unrelated account.

### 4.3 What deletion does not reach

- Backups until they expire (§5).
- Copies the user made themselves (exports, clipboard, screenshots, shared files).
- Data already sent to a remote provider, if one was enabled (governed by that provider's terms).
- Model weights. Because there is no training on user content, there is nothing to unlearn.

## 5. Backups

- **Proposed:** daily encrypted database backups and file-storage snapshots, retained on a **rolling 14 days** [DECISION], with access restricted to named operators.
- Deleted data remains in backups until the backup containing it expires. The deletion dialog and the privacy page state this, for example: "Copies in encrypted backups are erased automatically within 14 days."
- **Restores:** if a backup is restored (disaster recovery), deletions that occurred after the backup was taken must be re-applied before the system is reopened. **Target:** keep a deletion journal (IDs only, no content) for the backup retention period to make this possible.
- Backups are never used for analytics, testing or development. Test environments use synthetic data only.

## 6. Export and access rights

| Right | MVP status | Mechanism |
|---|---|---|
| Access or export one session | **Target, in API v1** | `GET /sessions/{id}/export?format=txt|md|json` (optionally `analysis_id`) |
| Export all data (portability) | **Gap: planned for Beta** | Proposed `GET /me/export`: an archive of all sessions (JSON plus originals). Requires an API addition |
| Rectification | Partial | Display name and locale (`PATCH /me`); session titles and tags. Model outputs are not editable (they are records of what a model produced). Users can delete them |
| Erasure | **Target, in API v1** | Session and account deletion (§4) |
| Objection or restriction of processing | [DECISION] | Depends on jurisdiction. Since processing only happens on user request, the main lever is deletion |
| Response time for requests outside the product (e.g. by e-mail) | [DECISION]: proposed 30 days | Support process to be defined |

## 7. Inactive accounts [DECISION]

- **Proposed:** accounts with no sign-in for **24 months** are notified by e-mail 30 days in advance and then deleted as in §4.2.
- This depends on outbound e-mail capability (not in API v1). Until it exists, no inactive-account deletion takes place, and the privacy page says that data is kept until the user deletes it.

## 8. Consent for training

- **Default: off.** No user content (images, text, questions, answers, feedback) is used to train, fine-tune or evaluate models.
- There is no consent toggle in the MVP, because no such use exists. Offering one would imply a pipeline that does not exist.
- **If introduced later:**
  - Separate, explicit opt-in (not bundled with terms), with granular scope (e.g. "evaluation only" vs "training").
  - Recorded with a timestamp and policy version.
  - Revocable in Settings, which stops future use.
  - The consent copy states that contributions already incorporated into trained weights cannot be removed.
  - Data used under consent gets its own retention rule [DECISION].
- Internal quality evaluation uses synthetic or licensed public datasets only.

## 9. Children

- **[DECISION]** minimum age (proposed 16+) and handling of accounts discovered to belong to younger users (proposed: delete as in §4.2). Depends on jurisdiction.

## 10. Legal holds and law-enforcement requests

- **[DECISION]** a process for legal holds that suspend deletion, and for responding to lawful requests, including notifying users where permitted. None exists yet.

## 11. Implementation checklist (targets)

- [ ] Cascade and file deletion tests (Security ST-6).
- [ ] Token purge job (C3).
- [ ] Log retention configured in the log sink (C10, C11).
- [ ] Backup schedule, encryption and expiry configured; deletion journal for restores (§5).
- [ ] Client caches cleared on sign-out and account deletion (C15).
- [ ] Privacy page copy matches the decided values in this document.

## 12. Decisions required (summary)

| # | Decision | Proposed default |
|---|---|---|
| R-D1 | Jurisdiction and applicable law | – (blocking for public launch) |
| R-D2 | Application log retention | 30 days |
| R-D3 | Security audit log retention (incl. IP) | 90 days |
| R-D4 | Backup retention window | Rolling 14 days |
| R-D5 | Inactive-account deletion period | 24 months, with 30-day notice |
| R-D6 | Full-account export timing | Beta |
| R-D7 | Minimum age | 16+ |
| R-D8 | Retention of the deletion event in the audit log | UUID only, 90 days |
| R-D9 | Remote provider retention terms acceptable for use | None enabled |
| R-D10 | Response time for out-of-product data requests | 30 days |
