# AI Vision Assistant — mobile (Flutter)

The Android/iOS client for AI Vision Assistant, built to the **Aperture Atlas** identity
(`docs/design/CREATIVE_DIRECTION.md`) against API contract v1 (`docs/architecture/API_SPECIFICATION.md`).
Arabic is the default locale (RTL); English is fully supported.

## Requirements

- Flutter **3.50.x** / Dart **3.14** (Material lives in the decoupled `material_ui` package from this
  Flutter version on; this app imports `package:material_ui/material_ui.dart`, not `flutter/material.dart`).
- Android SDK + emulator, or Xcode + iOS simulator.
- The API running locally (`apps/api`, FastAPI) or reachable over HTTPS.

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

Gallery access on Android 13+ uses the system photo picker (no storage permission). PDF upload is
accepted by the API but not offered by the mobile picker yet (image_picker is images-only).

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
  upload validation.
- `test/widgets/` — RTL workspace, BASIC stamp without region boxes, iris analysing only while a
  request is in flight, interview failure + retry, **text scale 2.0** on every screen (ar/en, 390 and
  320 dp wide), iris semantics per state (EN + AR labels).
- `test/goldens/*.png` — key screens in Arabic and English, rendered with the bundled fonts.
  Goldens are platform-sensitive (font rasterisation); regenerate them on the CI platform.
