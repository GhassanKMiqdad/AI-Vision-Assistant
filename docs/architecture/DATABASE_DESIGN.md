# Database Design — as built (v1)

> Status: describes what `services/api` ships today (`ava_api/db/models.py`, Alembic revision
> `0001`). PostgreSQL 16 is the production target; the same models run on SQLite (aiosqlite)
> for tests and zero-config local runs. Change the models and add a migration in the same PR.

## 1. Entity overview

```
users 1 ──< refresh_tokens          (login families; hashed tokens)
  1
  └──< sessions 1 ──< analyses      (describe / ocr / document results, incl. failures)
                 1 ──< messages     (conversation turns, user + assistant)
```

Every arrow is a foreign key with **`ON DELETE CASCADE`**. Deleting a user removes every
row they own in one statement; deleting a session removes its analyses and messages.

Conventions:

- Primary keys: UUIDv4 generated in the application (`uuid` on PostgreSQL, `CHAR(32)` on SQLite).
- Timestamps: `timestamptz`, always UTC. A `UTCDateTime` type decorator normalises to UTC on
  write and returns tz-aware values on read (SQLite has no tz support). The API serialises
  them as ISO-8601 with milliseconds and `Z`.
- Enumerations are short strings guarded by `CHECK` constraints (portable, easy to extend
  with a migration; no native PG enums to alter).
- JSON columns: `JSONB` on PostgreSQL, `JSON` elsewhere (`JSON().with_variant(JSONB(), "postgresql")`).
- Constraint names follow a fixed naming convention (`pk_`, `fk_`, `uq_`, `ck_`, `ix_`), so
  migrations are deterministic.

## 2. Tables

### `users`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `email` | varchar(254) **unique** | stored trimmed + lower-cased (case-insensitive identity) |
| `password_hash` | varchar(255) | Argon2id PHC string; re-hashed on login if parameters change |
| `display_name` | varchar(100) null | |
| `locale` | varchar(2) | `ar` \| `en` (CHECK), default `ar` |
| `created_at`, `updated_at` | timestamptz | |

### `refresh_tokens`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `user_id` | uuid FK → users CASCADE | indexed |
| `family_id` | uuid | indexed; one family per login, shared by all rotations |
| `token_hash` | char(64) **unique** | SHA-256 hex of the opaque 256-bit token; the token itself is never stored |
| `created_at`, `expires_at` | timestamptz | `expires_at` indexed (purge job) |
| `revoked_at` | timestamptz null | set when rotated, logged out, or family revoked |
| `revoked_reason` | varchar(32) null | `rotated` \| `logout` \| `reuse_detected` |

Rotation: a refresh marks the presented row `revoked_at=now, reason=rotated` and inserts a
new row in the same family (row locked with `SELECT … FOR UPDATE` on PostgreSQL). Presenting
a row that is already revoked is treated as token theft: every live token in the family is
revoked (`reuse_detected`). Logout revokes the whole family. Access JWTs are stateless (15 min)
and are not revoked; they stop working once the user row is gone.

### `sessions`

One uploaded image or PDF plus everything derived from it.

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `owner_id` | uuid FK → users CASCADE | every query filters on it (ownership isolation → 404) |
| `title` | varchar(200) | NFC, control chars removed; defaults to filename stem or localised "Image"/"Document" |
| `pinned` | boolean | |
| `tags` | JSONB list of strings | ≤ 10, each ≤ 32 chars, de-duplicated |
| `language` | varchar(2) | default analysis/answer language (form field, else user locale) |
| `source_kind` | varchar(8) | `image` \| `pdf` (CHECK) |
| `snippet` | varchar(300) null | first line of the latest completed analysis summary, else its extracted text (≤ 280 chars); used by history + search |
| `storage_prefix` | varchar(200) | `users/{owner_id}/sessions/{id}` |
| `preview_mime` | varchar(32) | always `image/jpeg` today |
| `original_mime` | varchar(32) | sniffed upload type (`image/png`, `application/pdf`, …) |
| `stored_original_mime` | varchar(32) | type of the stored `original` variant |
| `width`, `height` | int | full-resolution, orientation-corrected (PDF: page-1 render) |
| `preview_width`, `preview_height` | int | dimensions of the preview the models see |
| `size_bytes` | int | uploaded file size |
| `page_count` | int null | PDFs only |
| `sha256` | char(64) | of the uploaded bytes (dedupe / ETag) |
| `created_at`, `updated_at` | timestamptz | `updated_at` bumps on PATCH, analyses and messages |

### `analyses`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `session_id` | uuid FK → sessions CASCADE | |
| `kind` | varchar(16) | `describe` \| `ocr` \| `document` |
| `status` | varchar(16) | `completed` \| `failed` (`pending`/`processing` reserved for async v2) |
| `language` | varchar(2) | |
| `provider`, `model`, `mode` | varchar | provenance (`ProviderRef`); mode `live`\|`basic`\|`demo` |
| `result` | JSONB null | `ava_ai.contracts.AnalysisResult` as JSON; null iff failed |
| `error` | JSONB null | `ErrorBody` `{code, message, details, request_id}` |
| `summary_text`, `full_text` | text null | denormalised copies of `result.summary` / `result.full_text` for portable search |
| `duration_ms` | int null | |
| `created_at`, `completed_at` | timestamptz | `completed_at` = time the final status was reached (also for failures) |

### `messages`

| Column | Type | Notes |
|---|---|---|
| `id` | uuid PK | |
| `session_id` | uuid FK → sessions CASCADE | |
| `role` | varchar(16) | `user` \| `assistant` |
| `content` | text | question, answer, or (failed assistant) the user-safe error text |
| `language` | varchar(2) | |
| `provider`, `model`, `mode` | varchar null | assistant only |
| `status` | varchar(16) | `completed` \| `failed` |
| `error` | JSONB null | `ErrorBody` for failed assistant messages |
| `duration_ms` | int null | |
| `created_at` | timestamptz | assistant reply is always ≥ 1 ms after its question (stable ordering) |

## 3. Indexes

| Index | Columns | Serves |
|---|---|---|
| `ix_sessions_owner_updated` | `(owner_id, updated_at, id)` | history list + keyset pagination (scanned backwards for `DESC`) |
| `ix_sessions_owner_pinned` | `(owner_id, pinned)` | `?pinned=` filter |
| `ix_sessions_tags_gin` | GIN on `tags` (PostgreSQL) | `?tag=` via `tags @> '["tag"]'` (SQLite: `json_each`) |
| `ix_analyses_session_created` | `(session_id, created_at)` | detail view, latest completed analysis, search `EXISTS` |
| `ix_messages_session_created` | `(session_id, created_at)` | detail view, last-12-turn history |
| `ix_refresh_tokens_user_id`, `_family_id`, `_expires_at` | | cascade, family revocation, purge |
| `uq_users_email`, `uq_refresh_tokens_token_hash` | unique | login lookup, refresh lookup |

**Pagination** is keyset, not offset: the cursor is base64url JSON `[updated_at ISO, id hex]`
and the next page is `WHERE (updated_at, id) < (cursor)` ordered by `updated_at DESC, id DESC`.

**Search** (`?q=`) is a portable case-insensitive substring match (`ILIKE`; SQLite `lower() LIKE`)
over `sessions.title`, `sessions.snippet` and an `EXISTS` over `analyses.summary_text` /
`analyses.full_text`, with `%`/`_` escaped. This is a sequential scan per user, acceptable at
v1 volumes. Future: PostgreSQL `pg_trgm` GIN indexes on those columns (Arabic-safe, no
stemming needed) or a `tsvector` column; neither changes the API.

## 4. Deletion semantics

| Action | Database | Files |
|---|---|---|
| `DELETE /sessions/{id}` | row deleted → analyses + messages cascade | `delete_prefix(users/{uid}/sessions/{id})` after commit |
| `DELETE /me` | user deleted → refresh tokens, sessions → analyses, messages cascade | `delete_prefix(users/{uid})` after commit; cookies cleared |

Files are removed **after** the commit: a crash in between leaves orphaned files (never rows
pointing at missing files). Orphans are detectable as `users/{uid}/` (or `…/sessions/{sid}/`)
prefixes without a matching row — see retention hooks. Cascades are enforced by the database
(SQLite via `PRAGMA foreign_keys=ON`); ORM relationships use `passive_deletes=True`.

## 5. Stored files (not in the database)

Per session, under `users/{owner_id}/sessions/{session_id}/`:

| Key | Content |
|---|---|
| `preview.jpg` | JPEG q≈88, longest edge ≤ 2048, alpha flattened onto white, sRGB, **no metadata** |
| `original.{jpg,png,webp}` | full-resolution re-encode in the source format, **no metadata** (PDF: page 1 at 150 DPI, JPEG) |
| `pages/0002.jpg …` | PDF pages 2..N as previews |
| `text.json` | PDF native text layer `{"pages": [str, …]}` |

The uploaded bytes themselves are never stored (so EXIF/GPS cannot leak through the
`original` variant, and PDFs' embedded metadata/attachments are discarded). Storage goes
through the `Storage` protocol (`LocalStorage` today; an S3-compatible/MinIO adapter is the
planned production backend).

## 6. Failed AI calls (persistence decision)

- Analysis, `ProviderUnavailable` (capability not configured/reachable): **not stored**, request
  returns `503 provider_unavailable`.
- Analysis, any other engine error (`provider_error`, `provider_timeout`, `invalid_image`,
  unexpected exceptions → `provider_error`, API-side timeout → `provider_timeout`): stored with
  `status='failed'`, `result=NULL`, `error` set; returned with `201`.
- Messages: the user message is committed **before** the engine call; on any engine error
  (including unavailable) an assistant message with `status='failed'` and `error` is stored and
  returned with `201`. Failed assistant messages are excluded from the history sent to models.

## 7. JSON columns

| Column | Shape | Why JSON |
|---|---|---|
| `sessions.tags` | `string[]` | small bounded list; GIN-indexed containment on PG |
| `analyses.result` | `AnalysisResult` | owned by the AI contract, versioned with it; read whole, never joined |
| `analyses.error`, `messages.error` | `ErrorBody` | mirrors the API envelope |

Anything the API filters on is promoted to a real column (`summary_text`, `full_text`,
`snippet`, `status`, `kind`). If `AnalysisResult` evolves incompatibly, write a data migration
or read old rows tolerantly — `result` rows are validated against the current model on read.

## 8. Migration workflow

```bash
cd services/api
uv run alembic upgrade head                                  # apply
uv run alembic revision --autogenerate -m "add x"            # generate, then REVIEW
uv run alembic check                                         # fails if models ≠ migrations
uv run alembic downgrade -1                                  # every migration must downgrade
```

- `migrations/env.py` is async and resolves the URL from `-x dburl=…`, then `AVA_DATABASE_URL`.
- Migrations use plain SQLAlchemy types (not app type decorators) so they never break when app
  code changes. SQLite runs in batch mode for ALTERs.
- Tests build the schema from ORM metadata; `alembic check` against a migrated database (CI)
  guards that the two never drift. Verified for `0001`: upgrade/downgrade on PostgreSQL 16
  (`ava_dev`) and SQLite.
- Expand/contract for zero-downtime changes: add nullable column → backfill → enforce; never
  rename in place.

## 9. Retention hooks (not yet scheduled)

| Job | Query | Notes |
|---|---|---|
| Purge refresh tokens | `DELETE FROM refresh_tokens WHERE expires_at < now() - interval '7 days'` | uses `ix_refresh_tokens_expires_at` |
| Orphan file sweep | list `users/*/sessions/*` prefixes, delete those with no `sessions` row | covers crashes between commit and file delete |
| Inactive-session retention (policy TBD) | `sessions WHERE updated_at < cutoff` → normal session delete path | must go through the service to remove files |
| Account deletion | `DELETE /me` is immediate and complete (no soft delete) | backups must honour the same retention window |
