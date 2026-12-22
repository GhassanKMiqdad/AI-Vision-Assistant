// Golden screenshots of key screens in Arabic and English, rendered with the
// bundled typefaces. Regenerate with:
//   flutter test --update-goldens test/goldens
@Tags(['golden'])
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:ai_vision_assistant/features/auth/auth_screen.dart';
import 'package:ai_vision_assistant/features/auth/password_reset_screen.dart';
import 'package:ai_vision_assistant/features/history/history_screen.dart';
import 'package:ai_vision_assistant/features/session/session_screen.dart';
import 'package:ai_vision_assistant/features/settings/settings_screen.dart';
import 'package:ai_vision_assistant/features/workspace/image_source.dart';
import 'package:ai_vision_assistant/features/workspace/workspace_controller.dart';
import 'package:ai_vision_assistant/features/workspace/workspace_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/agent_backend.dart';
import '../support/app.dart';
import '../support/fixtures.dart';
import '../support/harness.dart';

FakeAdapter backend({
  String visionMode = 'live',
  Map<String, dynamic>? session,
  List<Map<String, dynamic>>? history,
  Uint8List? image,
}) {
  final img = image ?? fixtureImage();
  return FakeAdapter((o) {
    final p = o.path;
    if (p == '/capabilities') return FakeResponse(200, capabilitiesJson(visionMode: visionMode));
    if (p.endsWith('/image')) return FakeResponse.bytes(img);
    if (p == '/sessions') return FakeResponse(200, {'items': history ?? [], 'next_cursor': null});
    if (p.startsWith('/sessions/')) return FakeResponse(200, session ?? sessionDetailJson());
    return const FakeResponse(404);
  });
}

final _history = [
  summaryJson(
    1,
    pinned: true,
    title: 'Desk, morning light',
    snippet: 'A wooden desk in side light from a window: a full white mug, an open notebook…',
  ),
  summaryJson(2, title: 'Electricity bill — October', snippet: 'Total due 412.50 SAR · Due date 12 Nov 2026'),
  summaryJson(3, title: 'Street sign, Jeddah', snippet: 'Text found: «شارع الملك عبدالعزيز» · King Abdulaziz Rd'),
  summaryJson(4, title: 'Prescription label', snippet: 'Take one tablet twice daily after meals.'),
  summaryJson(5, title: 'Bookshelf'),
];

final _historyAr = [
  summaryJson(
    1,
    pinned: true,
    title: 'مكتب في ضوء الصباح',
    snippet: 'مكتب خشبي في ضوء نافذة جانبي: كوب قهوة أبيض، ودفتر مفتوح…',
  ),
  summaryJson(2, title: 'فاتورة الكهرباء — أكتوبر', snippet: 'المبلغ المستحق 412.50 ريال · تاريخ الاستحقاق 12 نوفمبر'),
  summaryJson(3, title: 'لافتة شارع، جدة', snippet: 'نص: «شارع الملك عبدالعزيز» · King Abdulaziz Rd'),
  summaryJson(4, title: 'ملصق وصفة طبية', snippet: 'قرص واحد مرتين يوميًا بعد الأكل.'),
];

Future<void> shot(
  WidgetTester tester,
  Widget screen,
  String name, {
  HarnessOptions options = const HarnessOptions(),
  FakeAdapter? adapter,
}) async {
  await loadAvaFonts();
  await pumpHarness(tester, screen, options: options, adapter: adapter ?? backend());
  await pumpFrames(tester, 900);
  await settleImages(tester);
  await pumpFrames(tester, 900);
  await expectLater(find.byType(Navigator).first, matchesGoldenFile('$name.png'));
}

/// The agent trace, framed from the live entry down (the stage stays
/// pinned above; the reading is scrolled to the run).
Future<void> agentShot(WidgetTester t, String name, {required String language, required bool dark, required bool finish}) async {
  await loadAvaFonts();
  final b = AgentBackend(language: language);
  final script = Script();
  b.agentResponses.add(script.response);
  await pumpHarness(
    t,
    const SessionScreen(sessionId: sessionId),
    options: HarnessOptions(language: language, dark: dark, size: Size(390, finish ? 1560 : 1180)),
    adapter: b.adapter,
  );
  await pumpFrames(t, 600);
  await settleImages(t);
  await startAgent(t, agentTask(language), allowWrite: true);
  script.send(agentScriptFrames(language: language));
  if (finish) {
    b.storeExchange();
    script.send(agentFinishFrames(language: language));
    unawaited(script.close());
  }
  await pumpFrames(t, 900);
  // Frame from the task (the human voice) down.
  final anchor = find.text(agentTask(language)).first;
  await t.ensureVisible(anchor);
  await pumpFrames(t, 900);
  await settleImages(t);
  await expectLater(find.byType(Navigator).first, matchesGoldenFile('$name.png'));
  if (!finish) {
    script.send(agentFinishFrames(language: language));
    unawaited(script.close());
    await pumpFrames(t, 400);
  }
}

void main() {
  testWidgets('workspace · ar · obsidian', (t) async {
    await shot(t, const WorkspaceScreen(), 'workspace_ar_obsidian');
  });

  testWidgets('workspace · en · paper · basic mode banner', (t) async {
    await shot(
      t,
      const WorkspaceScreen(),
      'workspace_en_paper_basic',
      options: const HarnessOptions(language: 'en', dark: false),
      adapter: backend(visionMode: 'basic'),
    );
  });

  testWidgets('session · ar · obsidian', (t) async {
    await shot(t, const SessionScreen(sessionId: sessionId), 'session_ar_obsidian');
  });

  testWidgets('session plate (tall) · en · obsidian', (t) async {
    await shot(
      t,
      const SessionScreen(sessionId: sessionId),
      'session_en_plate_tall',
      options: const HarnessOptions(language: 'en', size: Size(390, 2400)),
      adapter: backend(
        session: sessionDetailJson(
          analyses: [describeAnalysisJson(language: 'en')],
          messages: interviewJson(arabic: false),
        ),
      ),
    );
  });

  testWidgets('session · en · paper · basic stamp', (t) async {
    await shot(
      t,
      const SessionScreen(sessionId: sessionId),
      'session_en_paper_basic',
      options: const HarnessOptions(language: 'en', dark: false, size: Size(390, 1500)),
      adapter: backend(
        visionMode: 'basic',
        session: sessionDetailJson(analyses: [basicAnalysisJson()], messages: []),
      ),
    );
  });

  testWidgets('archive · en · obsidian', (t) async {
    await shot(
      t,
      const HistoryScreen(),
      'archive_en_obsidian',
      options: const HarnessOptions(language: 'en'),
      adapter: backend(history: _history),
    );
  });

  testWidgets('archive · ar · paper', (t) async {
    await shot(
      t,
      const HistoryScreen(),
      'archive_ar_paper',
      options: const HarnessOptions(dark: false),
      adapter: backend(history: _historyAr),
    );
  });

  testWidgets('settings · ar · obsidian', (t) async {
    await shot(t, const SettingsScreen(), 'settings_ar_obsidian', options: const HarnessOptions(size: Size(390, 1100)));
  });

  testWidgets('sign in · en · obsidian', (t) async {
    await shot(t, const AuthScreen(), 'auth_en_obsidian', options: const HarnessOptions(language: 'en'));
  });

  testWidgets('agent trace (live) · ar · obsidian', (t) async {
    await agentShot(t, 'agent_trace_ar_obsidian', language: 'ar', dark: true, finish: false);
  });

  testWidgets('agent answer + trace · en · paper', (t) async {
    await agentShot(t, 'agent_trace_en_paper', language: 'en', dark: false, finish: true);
  });

  // ---- the whole app: router, bottom navigation, real start-up ---------------

  Future<void> appShot(WidgetTester t, String name) async {
    await settleImages(t);
    await pumpFrames(t, 600);
    await expectLater(find.byType(Navigator).first, matchesGoldenFile('$name.png'));
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  testWidgets('app home · ar · 360×800', (t) async {
    await loadAvaFonts();
    await pumpApp(t, size: const Size(360, 800), lang: 'ar');
    await appShot(t, 'app_home_ar_360');
  });

  testWidgets('app home · en · paper · 390×844', (t) async {
    await loadAvaFonts();
    await pumpApp(t, size: const Size(390, 844), lang: 'en', dark: false);
    await appShot(t, 'app_home_en_paper_390');
  });

  testWidgets('app history · en · tablet', (t) async {
    await loadAvaFonts();
    await pumpApp(t, size: const Size(820, 1180), lang: 'en', adapter: appBackend(history: _history));
    await t.tap(key('nav-history'));
    await pumpFrames(t, 600);
    await appShot(t, 'app_history_en_tablet');
  });

  testWidgets('app offline start · ar', (t) async {
    await loadAvaFonts();
    await pumpApp(t, size: const Size(390, 844), lang: 'ar', adapter: appBackend(offline: true));
    await appShot(t, 'app_offline_ar');
  });

  // ---- states and accessibility ---------------------------------------------

  testWidgets('document, page 2 · ar · paper', (t) async {
    await loadAvaFonts();
    await pumpHarness(
      t,
      const SessionScreen(sessionId: sessionId),
      options: const HarnessOptions(dark: false, size: Size(390, 1000)),
      adapter: appBackend(session: pdfSessionJson(language: 'ar')),
    );
    await pumpFrames(t, 600);
    await settleImages(t);
    await t.tap(key('page-thumb-2'));
    await pumpFrames(t, 600);
    await appShot(t, 'session_pdf_page2_ar_paper');
  });

  testWidgets('inspect mode · ar', (t) async {
    await loadAvaFonts();
    await pumpHarness(t, const SessionScreen(sessionId: sessionId), adapter: backend());
    await pumpFrames(t, 600);
    await settleImages(t);
    await t.tap(key('source-inspect'));
    await pumpFrames(t, 600);
    await appShot(t, 'inspect_ar_obsidian');
  });

  testWidgets('upload failed · en · 360', (t) async {
    await loadAvaFonts();
    final c = await pumpHarness(
      t,
      const WorkspaceScreen(),
      options: const HarnessOptions(language: 'en', size: Size(360, 800)),
      adapter: appBackend(),
      overrides: [imageSourceProvider.overrideWithValue(_TooLarge())],
    );
    await pumpFrames(t, 300);
    unawaited(c.read(workspaceControllerProvider.notifier).capture(CaptureSource.document));
    await pumpFrames(t, 600);
    await appShot(t, 'upload_rejected_en_360');
  });

  testWidgets('session · en · high contrast · paper', (t) async {
    await shot(
      t,
      const SessionScreen(sessionId: sessionId),
      'session_en_paper_contrast',
      options: const HarnessOptions(language: 'en', dark: false, highContrast: true),
    );
  });

  testWidgets('session · ar · text 200% · reduced motion · 360', (t) async {
    await shot(
      t,
      const SessionScreen(sessionId: sessionId),
      'session_ar_text200_360',
      options: const HarnessOptions(textScale: 2, reducedMotion: true, size: Size(360, 1200)),
    );
  });

  testWidgets('history empty · ar', (t) async {
    await shot(t, const HistoryScreen(), 'archive_empty_ar');
  });

  testWidgets('password reset · ar', (t) async {
    await shot(t, const PasswordResetScreen(), 'reset_ar_obsidian');
  });
}

class _TooLarge implements ImageSourceService {
  @override
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes}) async => PickedImage(
    bytes: Uint8List(0),
    name: 'scan.pdf',
    mimeType: 'application/pdf',
    declaredSize: 48 * 1024 * 1024,
  );
}
