# @ava/shared-contracts

`openapi.json` is the machine-readable v1 API contract, generated from the FastAPI service
(`services/api`). It is the source for client types; the human-readable intent is
[`docs/architecture/API_SPECIFICATION.md`](../../docs/architecture/API_SPECIFICATION.md).

## Regenerate

```bash
uv run python services/api/scripts/export_openapi.py          # write
uv run python services/api/scripts/export_openapi.py --check  # CI: fail if stale
```

Output is sorted and stable (no timestamps), so diffs show only real contract changes.
The service test suite fails if this file is out of date.

## Consuming it

- **Web (Next.js / TypeScript)**: generate types, e.g.
  `npx openapi-typescript packages/shared-contracts/openapi.json -o apps/web/src/lib/api/schema.d.ts`,
  and use `components["schemas"]["SessionDetail"]` etc. Call the API same-origin through the
  rewrite proxy with `X-AVA-Client: web` and add `X-AVA-CSRF: 1` to every POST/PATCH/DELETE.
- **Mobile (Flutter)**: models are mirrored by hand in `apps/mobile/lib/data/models/`; use
  this file (or `openapi-generator -g dart-dio`) to check field names, nullability and enums.
  Use `Authorization: Bearer`.

## Things to know

- Errors: every non-2xx body is `ErrorResponse` = `{"error": ErrorBody}`. `ErrorBody.code`
  is an enum; the full table (HTTP status ↔ code) is in API_SPECIFICATION.md §4.
  `details` is an object, `null`, or — for `validation_error` only — a list of `{loc, msg}`.
- Timestamps are ISO-8601 UTC with milliseconds and a `Z` suffix.
- `AnalysisResult`, `ProviderRef`, `ProviderStatus` and nested types come straight from the
  AI engine contracts (`ai/ava_ai/contracts.py`); treat `mode` per the honesty contract.
- `SessionPage.next_cursor` is opaque — pass it back unchanged as `?cursor=`.
