# AI Vision Assistant — mobile (Flutter)

The Android/iOS client for AI Vision Assistant, built to the **Aperture Atlas** identity
(`docs/design/CREATIVE_DIRECTION.md`) against API contract v1 (`docs/architecture/API_SPECIFICATION.md`).
Arabic is the default locale (RTL); English is fully supported.

## Requirements

- Flutter **3.50.x** / Dart **3.14** (Material lives in the decoupled `material_ui` package from this
  Flutter version on; this app imports `package:material_ui/material_ui.dart`, not `flutter/material.dart`).
- Android SDK + emulator, or Xcode + iOS simulator.
- The API running locally (`services/api`, FastAPI) or reachable over HTTPS.

## Run

```bash
cd apps/mobile
flutter pub get

# Android emulator — default API http://10.0.2.2:8000 (the emulator's alias for the host)
flutter run

# iOS simulator / web — default API http://localhost:8000
flutter run -d ios
flutter run -d chrome

# Any other server (physical device, staging…)
flutter run --dart-define=AVA_API_URL=https://api.example.org
```

| dart-define | Default | Meaning |
|---|---|---|
| `AVA_API_URL` | `http://10.0.2.2:8000` on Android, `http://localhost:8000` elsewhere | API origin (with or without `/api/v1`). |

Nothing secret is compiled in. There is no analytics, Firebase or paid service.

**Physical devices:** use your machine's LAN IP or an HTTPS tunnel in `AVA_API_URL`. Android release
builds only allow cleartext HTTP to `10.0.2.2`, `localhost` and `127.0.0.1`
(`android/app/src/main/res/xml/network_security_config.xml`); iOS allows local networking only
(`NSAllowsLocalNetworking`). Use HTTPS for anything else.

## Icons and launch screen

`node tool/make_icons.mjs` renders the launcher, web and iOS launch images from the iris mark
(`apps/web/src/app/icon.svg`). Android's adaptive/themed icon and splash use the vectors in
`android/app/src/main/res/drawable/`; the launch background follows the system light/dark setting.

## Auth & tokens

Mobile transport per the contract: `Authorization: Bearer <access>` plus `X-AVA-Client: mobile` on every
request. The access token lives in memory; the rotating refresh token is stored with
`flutter_secure_storage` (Keychain / Android Keystore). On a `401` the client refreshes **once**
(single-flight across concurrent requests) and retries the request **once**; multipart uploads are rebuilt
for the retry. A rejected refresh clears the token and signs the user out; an offline refresh does not.

## Permissions & platform config

| Platform | Setting | Where |
|---|---|---|
| Android | `CAMERA`, `INTERNET`; camera feature optional; `TTS_SERVICE` query (Android 11+) | `android/app/src/main/AndroidManifest.xml` |
| Android | App name `Vision Assistant` / `مساعد الرؤية` | `res/values/strings.xml`, `res/values-ar/strings.xml` |
| iOS | `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, localised EN/AR | `ios/Runner/Info.plist`, `ios/Runner/{en,ar}.lproj/InfoPlist.strings` |
| All | Bundle/application id `ai.visionassistant.*` | Gradle / Xcode project |

Gallery access on Android 13+ uses the system photo picker (no storage permission).

**Documents (PDF/JPEG/PNG/WEBP)** come from `file_picker` (13.x, `FileType.custom`): the system document
picker on Android (Storage Access Framework, no permission needed) and `UIDocumentPickerViewController` on
iOS (no Info.plist key needed for importing a copy; the plugin requires iOS 14+, the project targets 15).
The declared file size is checked against `/capabilities → limits.max_upload_bytes` *before* the file is
read; type is then sniffed from magic bytes and the file is uploaded as multipart like an image.
Not verified here: the native pickers on a device (no Android SDK / Xcode in this environment).

## Fonts (offline, production)

All five typefaces are **bundled** in `assets/fonts/` (OFL-1.1, licences alongside) and declared in
`pubspec.yaml`, so the app never fetches fonts at runtime and works offline:
Instrument Serif, Noto Naskh Arabic (variable), IBM Plex Sans (variable), IBM Plex Sans Arabic, IBM Plex Mono.
Variable weights are applied via `FontVariation`. We deliberately do not use `google_fonts`
(runtime fetching is unnecessary when the files ship with the app, and tests need deterministic glyphs).

## Architecture

```
lib/
  app.dart, main.dart          MaterialApp.router, theme/locale/motion resolution
  core/
    config/                    AppConfig (AVA_API_URL)
    theme/                     tokens.g.dart (GENERATED), AvaTheme ThemeExtension, typography
    motion/                    token easings (Cubic), MotionScope (reduced motion)
    l10n/                      ARB (ar, en) + generated AppLocalizations, error copy
    routing/                   go_router + focus-pull page transition
    widgets/                   design system (Iris, Viewfinder, MetaStrip, Plate, …)
  data/
    models/                    DTOs mirroring contract v1 (fromJson/toJson)
    api/                       ApiClient (dio, auth interceptor, error mapping), TokenStore
    repositories.dart, providers.dart
  features/{auth,workspace,session,history,settings}/   screens + Riverpod controllers
```

Design tokens: `lib/core/theme/tokens.g.dart` is generated — never hand-edit it. Regenerate with
`node packages/design-tokens/build.mjs` from the repo root.

### Agent (API v1.1)

`POST /sessions/{id}/agent/runs` streams `text/event-stream`. `ApiClient.runAgent` posts with dio
(`ResponseType.stream`, Bearer + `X-AVA-Client: mobile`; a `401` refreshes once *before* any byte is
streamed) and parses the bytes incrementally (`data/api/sse.dart`: chunked UTF-8 decoding, frames split
on blank lines, `:` keep-alive comments ignored, frames/characters split across chunks handled) into typed
`AgentEvent`s. Error envelopes (`503 provider_unavailable`, `404`, `422`, `429` + `Retry-After`) map to
`ApiException`; a stream that breaks, stalls for 60 s (four missed keep-alives) or ends without
`final`/`error` becomes `ApiErrorCode.connectionLost`. Cancelling closes the connection (the server
records the run as cancelled).

UI (`features/session/agent_*.dart`): an **Ask / Agent** switch in the composer (Agent is dimmed and
explains itself when `capabilities.agent.mode == unavailable`), an **Allow changes (tags & title)** toggle
(off by default → `allow_write`), and a live **lens-detent trace**: a rail in the interview margin with one
Lumen tick per tool call (major tick per model turn), localized tool labels, summarized arguments, status
and mono LTR durations; a failed call turns its tick danger. The iris analyses only while the stream is
open. The answer is printed in the machine voice with an `AGENT · model · N tools · s` stamp and an
**Execution log** sheet (`GET …/agent/runs/{run_id}`). Past agent answers (`provider.provider == "agent"`)
are matched to their run via `GET …/agent/runs` (by `assistant_message_id`). After every run the session
is re-read (tools may add analyses, tags or a title). Steps are announced to screen readers; reduced
motion renders a static list.

### Export

The plate's **Export** tool calls `GET /sessions/{id}/export?format=txt|md|json&analysis_id=…` and hands
the server's file (name from `Content-Disposition`) to the share sheet (`share_plus`, `XFile.fromData`).
**Copy** still copies the reading as plain text. History thumbnails use `GET …/image?variant=thumb`;
the session stage keeps the preview variant.

Localisation: edit `lib/core/l10n/arb/app_{en,ar}.arb`, then `flutter gen-l10n`.
Layout is logical only (`EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`);
technical values (sizes, dimensions, confidences) are LTR-isolated so they never reorder inside Arabic.

## Tests

```bash
flutter analyze
flutter test                                   # unit + widget + golden comparison
flutter test --update-goldens test/goldens     # regenerate screenshots after a visual change
flutter build web --release                    # compile check without a mobile SDK
```

- `test/data/` — DTO parsing (failed analyses, null boxes, round-trips), error mapping, refresh-retry,
  upload validation; agent DTOs/events, the SSE parser (every split point, CRLF, Arabic cut at 1–7 byte
  chunks, malformed frames), agent client errors (401 refresh, 503/404/429, connection lost, cancel),
  export download + `Content-Disposition`.
- `test/widgets/` — RTL workspace, BASIC stamp without region boxes, iris analysing only while a
  request is in flight, interview failure + retry, **text scale 2.0** on every screen (ar/en, 390 and
  320 dp wide), iris semantics per state (EN + AR labels). `agent_test.dart`: agent unavailable state,
  scripted stream → detents → final with stamp, tool_error, lost connection + retry, 503, `allow_write`,
  stop, RTL, text scale 2.0, reduced motion, step semantics, execution log (live and past answers),
  export via the API, PDF picking + oversize refusal.
- `test/features/reliability_test.dart` — regression tests for account isolation (a failed upload, its
  retry and cached images of A are gone for B, also when A's response arrives late; a slow sign-out
  never wipes B's tokens), history races, offline restore, and byte-bounded image memory.
- `test/widgets/layout_test.dart` — the whole app with its bottom navigation: upload actions on screen
  at 360×800 and 390×844, composer above an open keyboard, per-page boxes, inspect alignment.
- `test/goldens/*.png` — key screens in Arabic and English, rendered with the bundled fonts (whole app at
  360/390/tablet widths, offline start, PDF page 2, inspect, 200% text, high contrast), including
  `agent_trace_ar_obsidian.png` (live run) and `agent_trace_en_paper.png` (finished run with stamp).
  Goldens are platform-sensitive (font rasterisation); regenerate them on the CI platform.
