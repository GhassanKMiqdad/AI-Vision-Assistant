import 'package:ai_vision_assistant/app.dart';
import 'package:ai_vision_assistant/data/api/token_store.dart';
import 'package:ai_vision_assistant/data/providers.dart';
import 'package:ai_vision_assistant/features/session/speech_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';
import 'harness.dart';

/// Answers a signed-in client with fixture data.
FakeAdapter appBackend({
  Map<String, dynamic>? session,
  List<Map<String, dynamic>> history = const [],
  String visionMode = 'live',
  bool offline = false,
}) => FakeAdapter((o) {
  if (offline) return const FakeResponse.connectionError();
  final p = o.path;
  if (p == '/auth/refresh') return FakeResponse(200, authJson());
  if (p == '/me') return FakeResponse(200, userJson());
  if (p == '/capabilities') return FakeResponse(200, capabilitiesJson(visionMode: visionMode));
  if (p.endsWith('/image')) return FakeResponse.bytes(fixtureImage());
  if (p == '/sessions') return FakeResponse(200, {'items': history, 'next_cursor': null});
  if (p.startsWith('/sessions/')) return FakeResponse(200, session ?? sessionDetailJson());
  return const FakeResponse(404);
});

/// The whole app (router and bottom navigation), signed in.
Future<void> pumpApp(WidgetTester t, {required Size size, required String lang, FakeAdapter? adapter, bool dark = true}) async {
  SharedPreferences.setMockInitialValues({
    'ava.lang': lang,
    'ava.theme': dark ? 'obsidian' : 'paper',
    'ava.motion': 'on',
  });
  final prefs = await SharedPreferences.getInstance();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(fakeClient(adapter ?? appBackend(), tokens: MemoryTokenStore('r'))),
      speechServiceProvider.overrideWithValue(FakeSpeech()),
    ],
    retry: (_, _) => null,
  );
  addTearDown(c.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: c, child: const AvaApp()));
  await pumpFrames(t, 1000);
}


/// A three-page PDF whose text boxes belong to pages 1 and 2; the vision model
/// saw page 1 unless [visualPages] says otherwise.
Map<String, dynamic> pdfSessionJson({String language = 'en', List<int> visualPages = const [1]}) {
  final base = describeAnalysisJson(language: language);
  final result = {
    ...base['result'] as Map<String, dynamic>,
    'visual_pages': visualPages,
    'text_pages': [1, 2],
    'text_blocks': [
      for (final page in [1, 2])
        {
          'text': 'Line on page $page',
          'confidence': 0.9,
          'box': {'x': 0.1, 'y': 0.1, 'w': 0.4, 'h': 0.1},
          'language': 'en',
          'line_index': page,
          'page': page,
        },
    ],
  };
  final session = sessionDetailJson(
    analyses: [
      {...base, 'result': result},
    ],
  );
  session['source_kind'] = 'pdf';
  session['image'] = {...session['image'] as Map<String, dynamic>, 'page_count': 3};
  return session;
}
