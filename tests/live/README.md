# Live end-to-end check (no mocks)

`web_live_flow.mjs` drives a real Chromium through the production web build, the real FastAPI service and the real AI engine (Tesseract OCR, basic vision mode):

**sign up → upload → OCR → describe → ask → Arabic archive**

It also fails on any browser console error.

1. **Start the API** in one terminal. This uses a SQLite file for convenience; point `AVA_DATABASE_URL` at PostgreSQL for a production-like run.

   ```bash
   cd services/api
   ```

   ```bash
   AVA_ENV=dev AVA_DATABASE_URL=sqlite+aiosqlite:////tmp/ava-live.sqlite3 ../../.venv/bin/alembic upgrade head
   ```

   ```bash
   AVA_ENV=dev AVA_DATABASE_URL=sqlite+aiosqlite:////tmp/ava-live.sqlite3 AVA_STORAGE_DIR=/tmp/ava-live-storage ../../.venv/bin/uvicorn ava_api.main:app --port 8000
   ```

2. **Start the web app** in a second terminal. It must be built with `AVA_API_URL=http://localhost:8000`, which is the default.

   ```bash
   cd apps/web && pnpm build && pnpm exec next start -p 3100 -H 127.0.0.1
   ```

3. **Run the flow** from the repo root:

   ```bash
   node tests/live/web_live_flow.mjs /path/to/image-with-text.png /tmp/live-shots
   ```

The image should contain the word "Invoice". The CI-style Python integration test generates such an image itself (`tests/integration`).
