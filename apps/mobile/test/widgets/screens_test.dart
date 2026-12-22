import 'dart:async';
import 'dart:typed_data';

import 'package:ai_vision_assistant/core/l10n/l10n.dart';
import 'package:ai_vision_assistant/core/widgets/iris_view.dart';
import 'package:ai_vision_assistant/features/auth/auth_screen.dart';
import 'package:ai_vision_assistant/features/history/history_screen.dart';
import 'package:ai_vision_assistant/features/session/session_screen.dart';
import 'package:ai_vision_assistant/features/settings/settings_screen.dart';
import 'package:ai_vision_assistant/features/workspace/image_source.dart';
import 'package:ai_vision_assistant/features/workspace/workspace_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

FakeAdapter backend({
  String visionMode = 'live',
  Map<String, dynamic>? session,
  List<Map<String, dynamic>>? history,
  FutureOr<FakeResponse> Function(RequestOptions o)? onPost,
}) {
  final img = fixtureImage();
  return FakeAdapter((o) {
    final p = o.path;
    if (o.method == 'POST' && onPost != null) return onPost(o);
    if (p == '/capabilities') return FakeResponse(200, capabilitiesJson(visionMode: visionMode));
    if (p.endsWith('/image')) return FakeResponse.bytes(img);
    if (p == '/sessions') return FakeResponse(200, {'items': history ?? [], 'next_cursor': null});
    if (p.startsWith('/sessions/')) return FakeResponse(200, session ?? sessionDetailJson());
    return const FakeResponse(404);
  });
}

class _FakeSource implements ImageSourceService {
  _FakeSource(this.image);
  final PickedImage? image;
  @override
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes}) async => image;
}

IrisState sessionIris(WidgetTester t) => t.widget<IrisView>(find.byKey(const ValueKey('session-iris'))).state;

void main() {
  setUpAll(loadAvaFonts);

  group('workspace', () {
    testWidgets('renders in Arabic with RTL direction', (t) async {
      await pumpHarness(t, const WorkspaceScreen(), adapter: backend());
      await pumpFrames(t, 400);
      final ctx = t.element(find.byType(WorkspaceScreen));
      expect(Directionality.of(ctx), TextDirection.rtl);
      expect(Localizations.localeOf(ctx).languageCode, 'ar');
      expect(find.text('التقط صورة'), findsOneWidget);
      expect(find.text('اختر صورة'), findsOneWidget);
      // The iris is the capture target and says so.
      final iris = t.widget<IrisView>(find.byKey(const ValueKey('workspace-iris')));
      expect(iris.onTap, isNotNull);
      expect(iris.state, IrisState.idle);
    });

    testWidgets('shows the BASIC capability banner when vision is not live', (t) async {
      await pumpHarness(
        t,
        const WorkspaceScreen(),
        options: const HarnessOptions(language: 'en'),
        adapter: backend(visionMode: 'basic'),
      );
      await pumpFrames(t, 400);
      expect(find.text('BASIC MODE'), findsOneWidget);
    });

    testWidgets('rejects an unsupported file client-side, before any upload', (t) async {
      final adapter = backend();
      await pumpHarness(
        t,
        const WorkspaceScreen(),
        options: const HarnessOptions(language: 'en'),
        adapter: adapter,
        overrides: [
          imageSourceProvider.overrideWithValue(
            _FakeSource(PickedImage(bytes: Uint8List.fromList('GIF89a....'.codeUnits), name: 'a.gif', mimeType: null)),
          ),
        ],
      );
      await pumpFrames(t, 300);
      await t.tap(find.text('Choose image'));
      await pumpFrames(t, 600);
      expect(find.textContaining('isn’t accepted'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(t.widget<IrisView>(find.byKey(const ValueKey('workspace-iris'))).state, IrisState.error);
    });
  });

  group('plate', () {
    testWidgets('BASIC result carries a stamp and draws no region boxes', (t) async {
      await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 1600)),
        adapter: backend(
          visionMode: 'basic',
          session: sessionDetailJson(analyses: [basicAnalysisJson()], messages: []),
        ),
      );
      await pumpFrames(t, 600);
      expect(find.byKey(const ValueKey('stamp-basic')), findsOneWidget);
      expect(find.text('BASIC'), findsOneWidget, reason: 'the word appears once, in the stamp');
      expect(find.byKey(const ValueKey('region-overlay')), findsNothing);
      expect(find.byKey(const ValueKey('region-overlay-empty')), findsOneWidget);
      // No findings are invented in basic mode.
      expect(find.text('NOT LOCATED ON THE IMAGE'), findsNothing);
    });

    testWidgets('live result draws only the regions the model returned', (t) async {
      await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 1600)),
        adapter: backend(
          session: sessionDetailJson(
            analyses: [describeAnalysisJson(language: 'en')],
            messages: [],
          ),
        ),
      );
      await pumpFrames(t, 600);
      expect(find.byKey(const ValueKey('region-overlay')), findsOneWidget);
      expect(find.byKey(const ValueKey('stamp-basic')), findsNothing);
      // 4 objects, 3 with boxes: the pen is listed but not located.
      expect(find.text('Pen'), findsOneWidget);
      expect(find.text('NOT LOCATED ON THE IMAGE'), findsOneWidget);
    });

    testWidgets('iris analyses only while the analysis request is in flight', (t) async {
      final gate = Completer<FakeResponse>();
      await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 1600)),
        adapter: backend(
          session: sessionDetailJson(analyses: [], messages: []),
          onPost: (_) => gate.future,
        ),
      );
      await pumpFrames(t, 400);
      expect(sessionIris(t), IrisState.armed, reason: 'image loaded, nothing read yet');
      await t.tap(find.text('Describe this image'));
      await pumpFrames(t, 300);
      expect(sessionIris(t), IrisState.analysing);
      gate.complete(FakeResponse(201, describeAnalysisJson(language: 'en')));
      await pumpFrames(t, 600);
      expect(sessionIris(t), IrisState.resolved);
      expect(find.text('A reading of the scene'), findsOneWidget);
    });
  });

  group('interview', () {
    testWidgets('failed answer shows the message and retries the same question', (t) async {
      final posts = <RequestOptions>[];
      await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 2600)),
        adapter: backend(
          session: sessionDetailJson(
            analyses: [describeAnalysisJson(language: 'en')],
            messages: interviewJson(arabic: false),
          ),
          onPost: (o) {
            posts.add(o);
            return FakeResponse(201, {
              'user_message': messageJson(id: 'm5', role: 'user', content: 'x'),
              'assistant_message': messageJson(
                id: 'm6',
                role: 'assistant',
                content: 'The first line is illegible at this resolution.',
                provider: {'provider': 'ollama', 'model': 'qwen2.5vl:7b', 'mode': 'live'},
              ),
            });
          },
        ),
      );
      await pumpFrames(t, 600);
      expect(find.byKey(const ValueKey('answer-failed-2')), findsOneWidget);
      expect(find.textContaining('This answer failed: The model returned a malformed answer.'), findsOneWidget);
      expect(find.text('Q1'), findsOneWidget);
      expect(find.text('Q2'), findsOneWidget);

      await t.ensureVisible(find.byKey(const ValueKey('retry-2')));
      await t.tap(find.byKey(const ValueKey('retry-2')));
      await pumpFrames(t, 600);
      expect(posts, hasLength(1));
      expect(posts.single.path, '/sessions/$sessionId/messages');
      expect((posts.single.data as Map)['content'], 'What does the first line of the notebook say?');
      expect(find.text('The first line is illegible at this resolution.'), findsOneWidget);
    });
  });

  group('text scale 2.0 — no overflow', () {
    const scaled = [('ar', Size(390, 844)), ('en', Size(390, 844)), ('en', Size(320, 640))];
    final screens = <String, Widget>{
      'workspace': const WorkspaceScreen(),
      'session': const SessionScreen(sessionId: sessionId),
      'archive': const HistoryScreen(),
      'settings': const SettingsScreen(),
      'auth': const AuthScreen(),
    };
    for (final (lang, size, reduced) in [
      for (final (lang, size) in scaled)
        for (final reduced in [false, true]) (lang, size, reduced),
    ]) {
      for (final entry in screens.entries) {
        testWidgets('${entry.key} · $lang · ${size.width.toInt()}w${reduced ? ' · reduced motion' : ''}', (t) async {
          await pumpHarness(
            t,
            entry.value,
            options: HarnessOptions(language: lang, textScale: 2.0, size: size, reducedMotion: reduced),
            adapter: backend(
              history: [
                summaryJson(1, title: 'Electricity bill — October', snippet: 'Total due 412.50 SAR'),
                summaryJson(2),
              ],
            ),
          );
          await pumpFrames(t, 800);
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('a picked PDF fits the stage while uploading, at text scale 2.0', (t) async {
    final pending = Completer<FakeResponse>();
    final pdf = PickedImage(
      bytes: Uint8List.fromList('%PDF-1.7 fixture'.codeUnits),
      name: 'a-rather-long-electricity-bill-october-2026.pdf',
      mimeType: 'application/pdf',
    );
    await pumpHarness(
      t,
      const WorkspaceScreen(),
      options: const HarnessOptions(textScale: 2.0, size: Size(320, 640), reducedMotion: true),
      adapter: backend(onPost: (_) => pending.future),
      overrides: [imageSourceProvider.overrideWithValue(_FakeSource(pdf))],
    );
    await pumpFrames(t, 300);
    await t.ensureVisible(find.byKey(const ValueKey('action-document')));
    await t.tap(find.byKey(const ValueKey('action-document')));
    await pumpFrames(t, 600);
    expect(find.byKey(const ValueKey('upload-progress')), findsOneWidget);
    expect(t.takeException(), isNull);
    pending.complete(const FakeResponse(500));
    await pumpFrames(t, 300);
  });

  group('iris semantics', () {
    testWidgets('label describes each state; reduced motion adds a text status', (t) async {
      late AppLocalizations l;
      for (final reduced in [false, true]) {
        for (final state in IrisState.values) {
          await pumpHarness(
            t,
            Builder(
              builder: (context) {
                l = context.l10n;
                return Center(child: IrisView(state: state, size: 120, showStatus: true));
              },
            ),
            options: HarnessOptions(language: 'en', reducedMotion: reduced),
          );
          await t.pump(const Duration(milliseconds: 50));
          final handle = t.ensureSemantics();
          final node = t.getSemantics(find.byType(IrisView));
          expect(node.label, state.describe(l), reason: '$state');
          expect(node.flagsCollection.isLiveRegion, isTrue);
          expect(find.byKey(const ValueKey('iris-status')), findsOneWidget);
          handle.dispose();
        }
      }
      // Arabic labels for TalkBack / VoiceOver.
      await pumpHarness(t, const Center(child: IrisView(state: IrisState.analysing)));
      await t.pump(const Duration(milliseconds: 50));
      final handle = t.ensureSemantics();
      expect(find.bySemanticsLabel('جارٍ التحليل. هناك طلب قيد التنفيذ.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('capture iris is a button with a hint', (t) async {
      final handle = t.ensureSemantics();
      await pumpHarness(
        t,
        Center(
          child: IrisView(state: IrisState.idle, onTap: () {}, semanticHint: 'Opens the camera'),
        ),
        options: const HarnessOptions(language: 'en'),
      );
      await t.pump(const Duration(milliseconds: 50));
      final node = t.getSemantics(find.byType(IrisView));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.hint, 'Opens the camera');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });
  });
}
