import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_vision_assistant/app.dart';
import 'package:ai_vision_assistant/core/config/app_config.dart';
import 'package:ai_vision_assistant/core/l10n/l10n.dart';
import 'package:ai_vision_assistant/core/theme/ava_theme.dart';
import 'package:ai_vision_assistant/data/api/api_client.dart';
import 'package:ai_vision_assistant/data/api/token_store.dart';
import 'package:ai_vision_assistant/data/models/models.dart';
import 'package:ai_vision_assistant/data/providers.dart';
import 'package:ai_vision_assistant/features/auth/auth_controller.dart';
import 'package:ai_vision_assistant/features/session/speech_service.dart';
import 'package:ai_vision_assistant/features/settings/settings_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const testIdentity = 'b0b3c4d5-0000-4000-8000-000000000001';

// ---- HTTP fake ----------------------------------------------------------------

class FakeResponse {
  const FakeResponse(this.status, [this.body, this.headers = const {}])
    : bytes = null,
      connectionError = false,
      stream = null;
  const FakeResponse.bytes(Uint8List this.bytes, {this.status = 200, this.headers = const {}})
    : body = null,
      connectionError = false,
      stream = null;
  const FakeResponse.connectionError()
    : status = 0,
      body = null,
      bytes = null,
      headers = const {},
      connectionError = true,
      stream = null;

  /// A streamed body (e.g. `text/event-stream`), delivered chunk by chunk.
  const FakeResponse.stream(Stream<List<int>> this.stream, {this.status = 200, this.headers = const {}})
    : body = null,
      bytes = null,
      connectionError = false;

  final int status;
  final Object? body;
  final Uint8List? bytes;
  final Map<String, String> headers;
  final bool connectionError;
  final Stream<List<int>>? stream;
}

typedef FakeHandler = FutureOr<FakeResponse> Function(RequestOptions o);

/// Minimal HttpClientAdapter: records requests, answers via [handler].
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  FakeHandler handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    requests.add(o);
    if (body != null) await body.drain<void>();
    final r = await handler(o);
    if (r.connectionError) {
      throw DioException.connectionError(requestOptions: o, reason: 'connection refused');
    }
    final headers = {
      for (final e in r.headers.entries) e.key: [e.value],
    };
    if (r.stream != null) {
      return ResponseBody(
        r.stream!.map(Uint8List.fromList),
        r.status,
        headers: {
          'content-type': ['text/event-stream; charset=utf-8'],
          ...headers,
        },
      );
    }
    if (r.bytes != null) {
      return ResponseBody.fromBytes(
        r.bytes!,
        r.status,
        headers: {
          'content-type': ['image/png'],
          ...headers,
        },
      );
    }
    return ResponseBody.fromString(
      r.body == null ? '' : jsonEncode(r.body),
      r.status,
      headers: {
        if (r.body != null) 'content-type': ['application/json'],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiClient fakeClient(FakeAdapter adapter, {TokenStore? tokens, String? access}) {
  final c = ApiClient(
    config: const AppConfig(apiOrigin: 'http://ava.test'),
    tokens: tokens ?? MemoryTokenStore('refresh-0'),
    adapter: adapter,
  );
  if (access != null) {
    c.adopt(
      AuthResponse(
        user: User(id: 'u', email: 'e@x.org', displayName: null, locale: AvaLanguage.ar, createdAt: DateTime(2026)),
        accessToken: access,
        refreshToken: null,
        tokenType: 'bearer',
        expiresIn: 900,
      ),
    );
  }
  return c;
}

// ---- speech fake ----------------------------------------------------------------

class FakeSpeech implements SpeechService {
  final ValueNotifier<bool> _s = ValueNotifier(false);
  final List<String> spoken = [];
  @override
  ValueListenable<bool> get speaking => _s;
  @override
  Future<bool> speak(String text, {required AvaLanguage language, required double rate}) async {
    spoken.add(text);
    _s.value = true;
    return true;
  }

  @override
  Future<void> stop() async => _s.value = false;
  @override
  void dispose() {}
}

// ---- fonts ------------------------------------------------------------------

bool _fontsLoaded = false;

/// Loads the bundled Aperture Atlas typefaces so widget/golden tests render
/// real glyphs instead of the test font.
Future<void> loadAvaFonts() async {
  if (_fontsLoaded) return;
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }

  await family('Instrument Serif', ['InstrumentSerif-Regular.ttf', 'InstrumentSerif-Italic.ttf']);
  await family('Noto Naskh Arabic', ['NotoNaskhArabic-VF.ttf']);
  await family('IBM Plex Sans', ['IBMPlexSans-VF.ttf']);
  await family('IBM Plex Sans Arabic', [
    'IBMPlexSansArabic-Regular.ttf',
    'IBMPlexSansArabic-Medium.ttf',
    'IBMPlexSansArabic-SemiBold.ttf',
  ]);
  await family('IBM Plex Mono', ['IBMPlexMono-Regular.ttf', 'IBMPlexMono-Medium.ttf']);
  _fontsLoaded = true;
}

Uint8List fixtureImage() => File('test/fixtures/still_life_small.png').readAsBytesSync();

// ---- app harness ------------------------------------------------------------

class HarnessOptions {
  const HarnessOptions({
    this.language = 'ar',
    this.dark = true,
    this.highContrast = false,
    this.textScale = 1.0,
    this.reducedMotion = false,
    this.size = const Size(390, 844),
  });

  final String language;
  final bool dark;
  final bool highContrast;
  final double textScale;
  final bool reducedMotion;
  final Size size;
}

/// Pumps [screen] inside the real theme/l10n/shell with faked services.
Future<ProviderContainer> pumpHarness(
  WidgetTester tester,
  Widget screen, {
  HarnessOptions options = const HarnessOptions(),
  FakeAdapter? adapter,
  List<Object?> overrides = const [],
  double devicePixelRatio = 2,
}) async {
  SharedPreferences.setMockInitialValues({
    'ava.lang': options.language,
    'ava.theme': options.dark ? 'obsidian' : 'paper',
    'ava.contrast': options.highContrast,
    'ava.motion': options.reducedMotion ? 'on' : 'off',
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = options.size * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);

  final api = fakeClient(adapter ?? FakeAdapter((o) => const FakeResponse(404)), access: 'access-0');
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(api),
      speechServiceProvider.overrideWithValue(FakeSpeech()),
      // Screens are pumped signed in as a fixed test identity (no restore
      // request); identity-scoping tests drive the real auth controller.
      currentIdentityProvider.overrideWithValue(testIdentity),
      decodedImageReleaseProvider.overrideWithValue(() {}),
      ...overrides.cast(),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _HarnessApp(options: options, child: screen),
    ),
  );
  await tester.pump();
  return container;
}

class _HarnessApp extends ConsumerWidget {
  const _HarnessApp({required this.options, required this.child});
  final HarnessOptions options;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ava = AvaTheme.resolve(
      dark: s.theme != ThemePref.paper,
      highContrast: s.highContrast,
      arabic: s.language == AvaLanguage.ar,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(ava),
      locale: s.locale,
      supportedLocales: avaSupportedLocales,
      localizationsDelegates: avaLocalizationsDelegates,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(options.textScale)),
        child: AvaShell(child: c!),
      ),
      home: child,
    );
  }
}

/// Decodes every Image currently in the tree (real async), then repaints.
Future<void> settleImages(WidgetTester tester) async {
  final images = tester.widgetList<Image>(find.byType(Image)).toList();
  final ctx = tester.element(find.byType(Navigator).first);
  await tester.runAsync(() async {
    for (final img in images) {
      await precacheImage(img.image, ctx);
    }
  });
  await tester.pump();
}

/// Advances frames without waiting for (deliberately endless) iris loops.
Future<void> pumpFrames(WidgetTester tester, [int ms = 1200]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
