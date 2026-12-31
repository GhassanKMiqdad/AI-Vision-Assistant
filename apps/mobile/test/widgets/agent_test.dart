import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:ai_vision_assistant/core/widgets/iris_view.dart';
import 'package:ai_vision_assistant/data/api/api_client.dart';
import 'package:ai_vision_assistant/features/session/export_sheet.dart';
import 'package:ai_vision_assistant/features/session/session_screen.dart';
import 'package:ai_vision_assistant/features/workspace/image_source.dart';
import 'package:ai_vision_assistant/features/workspace/workspace_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/agent_backend.dart';
import '../support/fixtures.dart';
import '../support/harness.dart';

IrisState sessionIris(WidgetTester t) => t.widget<IrisView>(find.byKey(const ValueKey('session-iris'))).state;

Future<void> pumpSession(WidgetTester t, AgentBackend b, {HarnessOptions? options}) async {
  await pumpHarness(
    t,
    const SessionScreen(sessionId: sessionId),
    options: options ?? HarnessOptions(language: b.language, size: const Size(390, 2200)),
    adapter: b.adapter,
  );
  await pumpFrames(t, 400);
}

class _FakeSharer implements FileSharer {
  final List<ExportedFile> shared = [];
  @override
  Future<void> share(ExportedFile file, {Rect? origin}) async => shared.add(file);
}

class _FakeSource implements ImageSourceService {
  _FakeSource(this.image);
  final PickedImage? image;
  CaptureSource? asked;
  int? maxBytes;
  @override
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes}) async {
    asked = source;
    this.maxBytes = maxBytes;
    return image;
  }
}

void main() {
  setUpAll(loadAvaFonts);

  group('agent availability', () {
    testWidgets('Agent is disabled with an explanation when capabilities.agent is unavailable', (t) async {
      final b = AgentBackend(agentMode: 'unavailable');
      await pumpSession(t, b);
      final handle = t.ensureSemantics();
      final node = t.getSemantics(find.byKey(const ValueKey('mode-agent')));
      expect(node.label, 'Agent, Unavailable');
      expect(node.hint, contains('needs a local model'));

      await t.tap(find.byKey(const ValueKey('mode-agent')));
      await t.pump();
      expect(find.byKey(const ValueKey('agent-unavailable-note')), findsOneWidget);
      expect(find.textContaining('The agent needs a local model'), findsOneWidget);
      expect(find.text('Set AVA_AGENT_MODEL to enable the agent.'), findsOneWidget, reason: 'server note');
      // Still in Ask mode: no write toggle, the ask hint, no agent request.
      expect(find.byKey(const ValueKey('agent-allow-write')), findsNothing);
      expect(find.text('Ask about this image'), findsOneWidget);
      expect(b.agentPosts, isEmpty);
      handle.dispose();
    });
  });

  group('agent run', () {
    testWidgets('scripted stream renders detents live, then the answer with the AGENT stamp', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      final readsBefore = b.sessionReads;

      await startAgent(t, agentTask('en'));
      final post = b.agentPosts.single;
      expect(post.data, {'task': agentTask('en'), 'language': 'en', 'allow_write': false});
      expect(post.headers['Accept'], 'text/event-stream');
      expect(sessionIris(t), IrisState.analysing, reason: 'request in flight');
      expect(find.byKey(const ValueKey('agent-live')), findsOneWidget);
      expect(find.byKey(const ValueKey('composer-stop')), findsOneWidget);

      script.send(agentScriptFrames().take(2)); // run_started + keep-alive
      await pumpFrames(t, 300);
      expect(find.text('Waiting for the model'), findsOneWidget);

      script.send(agentScriptFrames().skip(2).take(2)); // model_reply + tool_call read_text
      await pumpFrames(t, 300);
      expect(find.text('Reading text'), findsOneWidget);
      expect(find.text('RUNNING'), findsOneWidget);
      expect(find.text('Waiting for the model'), findsNothing, reason: 'a tool is running');

      script.send(agentScriptFrames().skip(4));
      await pumpFrames(t, 300);
      expect(find.text('Zooming in to read'), findsOneWidget);
      expect(find.text('0.8 s'), findsOneWidget);
      expect(find.text('zoom_and_read · x 0.47 y 0.21 · 0.42×0.20'), findsOneWidget);
      expect(find.text('Setting tags'), findsOneWidget);
      expect(sessionIris(t), IrisState.analysing);

      b.storeExchange();
      script.send(agentFinishFrames());
      unawaited(script.close());
      await pumpFrames(t, 800);

      expect(sessionIris(t), isNot(IrisState.analysing), reason: 'the run ended');
      expect(b.sessionReads, greaterThan(readsBefore), reason: 'session re-read after the run');
      expect(find.byKey(const ValueKey('agent-live')), findsNothing, reason: 'now printed by the interview');
      expect(find.text(agentAnswer('en')), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-stamp')), findsOneWidget);
      expect(find.text('AGENT'), findsWidgets);
      expect(find.text('QWEN2.5:7B'), findsOneWidget);
      expect(find.text('4 TOOLS'), findsWidgets);
      expect(find.text('6.2 s'), findsWidgets);
      expect(find.text('Reading text'), findsOneWidget, reason: 'the finished trace stays with its answer');
      expect(find.byKey(const ValueKey('composer-send')), findsOneWidget);
    });

    testWidgets('tool_error marks its detent failed with the message', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      final handle = t.ensureSemantics();
      await startAgent(t, agentTask('en'));
      script.send(agentScriptFrames());
      await pumpFrames(t, 400);
      expect(find.text('No vision model is configured.'), findsOneWidget);
      expect(find.text('provider_unavailable'), findsOneWidget);
      expect(find.text('Describing the image'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^Step 3: Describing the image, failed, 0\.03 seconds, No vision model')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Step 1: Reading text, done, 0.8 seconds'), findsOneWidget);
      expect(find.bySemanticsLabel('Step 4: Setting tags, running'), findsOneWidget);
      // Finish so no stream is left open.
      script.send(agentFinishFrames());
      unawaited(script.close());
      await pumpFrames(t, 400);
      handle.dispose();
    });

    testWidgets('a lost connection fails the run with a clear message; retry re-runs the same task', (t) async {
      final b = AgentBackend();
      final first = Script();
      final second = Script();
      b.agentResponses
        ..add(first.response)
        ..add(second.response);
      await pumpSession(t, b);
      await startAgent(t, agentTask('en'));
      first.send(agentScriptFrames().take(4));
      unawaited(first.close()); // no terminal event
      await pumpFrames(t, 400);

      expect(find.byKey(const ValueKey('agent-failed')), findsOneWidget);
      expect(find.textContaining('connection was lost'), findsOneWidget);
      expect(find.text('RUNNING'), findsNothing, reason: 'the interrupted call is not left spinning');
      expect(find.text('connection_lost'), findsOneWidget);
      expect(sessionIris(t), isNot(IrisState.analysing));

      await t.ensureVisible(find.byKey(const ValueKey('agent-retry')));
      await t.tap(find.byKey(const ValueKey('agent-retry')));
      await pumpFrames(t, 300);
      expect(b.agentPosts, hasLength(2));
      expect((b.agentPosts.last.data as Map)['task'], agentTask('en'));
      expect(find.byKey(const ValueKey('agent-failed')), findsNothing);

      b.storeExchange();
      second.send([...agentScriptFrames(), ...agentFinishFrames()]);
      unawaited(second.close());
      await pumpFrames(t, 800);
      expect(find.text(agentAnswer('en')), findsOneWidget);
    });

    testWidgets('503 before streaming shows the provider message and keeps the task for retry', (t) async {
      final b = AgentBackend();
      b.agentResponses.add(
        () => const FakeResponse(503, {
          'error': {'code': 'provider_unavailable', 'message': '', 'details': null, 'request_id': 'req-503'},
        }),
      );
      await pumpSession(t, b);
      await startAgent(t, agentTask('en'));
      await pumpFrames(t, 300);
      expect(find.byKey(const ValueKey('agent-failed')), findsOneWidget);
      expect(find.textContaining('isn’t configured on the server'), findsWidgets);
      expect(find.text('Request req-503'), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-retry')), findsOneWidget);
    });

    testWidgets('“Allow changes” is off by default and sends allow_write when on', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      final handle = t.ensureSemantics();
      await t.tap(find.byKey(const ValueKey('mode-agent')));
      await t.pump();
      var node = t.getSemantics(find.byKey(const ValueKey('agent-allow-write')));
      expect(node.flagsCollection.isToggled, Tristate.isFalse);
      expect(node.label, 'Allow changes (tags & title)');
      await t.tap(find.byKey(const ValueKey('agent-allow-write')));
      await t.pump();
      node = t.getSemantics(find.byKey(const ValueKey('agent-allow-write')));
      expect(node.flagsCollection.isToggled, Tristate.isTrue);

      await t.enterText(find.byKey(const ValueKey('composer')), agentTask('en'));
      await t.tap(find.byKey(const ValueKey('composer-send')));
      await pumpFrames(t, 300);
      expect((b.agentPosts.single.data as Map)['allow_write'], isTrue);
      script.send(agentScriptFrames().take(1));
      await pumpFrames(t, 200);
      expect(find.text('CHANGE'), findsOneWidget, reason: 'the write permission is printed under the task');
      script.send([...agentScriptFrames().skip(1), ...agentFinishFrames()]);
      unawaited(script.close());
      await pumpFrames(t, 400);
      handle.dispose();
    });

    testWidgets('stop cancels the run and returns to the composer', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      await startAgent(t, agentTask('en'));
      script.send(agentScriptFrames().take(4));
      await pumpFrames(t, 300);
      await t.ensureVisible(find.byKey(const ValueKey('agent-cancel')));
      await t.tap(find.byKey(const ValueKey('agent-cancel')));
      await pumpFrames(t, 300);
      expect(find.byKey(const ValueKey('agent-live')), findsNothing);
      expect(sessionIris(t), isNot(IrisState.analysing));
      expect(find.byKey(const ValueKey('composer-send')), findsOneWidget);
      unawaited(script.close());
    });

    testWidgets('Arabic: right-to-left trace with Arabic tool labels', (t) async {
      final b = AgentBackend(language: 'ar');
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      await startAgent(t, agentTask('ar'));
      script.send(agentScriptFrames(language: 'ar'));
      await pumpFrames(t, 400);
      final ctx = t.element(find.byKey(const ValueKey('agent-trace')));
      expect(Directionality.of(ctx), TextDirection.rtl);
      final trace = find.byKey(const ValueKey('agent-trace'));
      expect(find.descendant(of: trace, matching: find.text('قراءة النص')), findsOneWidget);
      expect(find.text('تكبير منطقة وقراءتها'), findsOneWidget);
      expect(find.text('تعيين الوسوم'), findsOneWidget);
      expect(find.text('مسار الوكيل'), findsOneWidget);
      // Durations stay Western-digit, left-to-right.
      final dur = t.widget<Text>(find.text('0.8 s'));
      expect(dur.textDirection, TextDirection.ltr);
      b.storeExchange();
      script.send(agentFinishFrames(language: 'ar'));
      unawaited(script.close());
      await pumpFrames(t, 800);
      expect(find.text(agentAnswer('ar')), findsOneWidget);
      expect(find.text('وكيل'), findsWidgets);
      expect(find.text('4 أدوات'), findsWidgets);
    });

    for (final (lang, size) in [('en', const Size(320, 640)), ('ar', const Size(390, 844))]) {
      testWidgets('text scale 2.0: the live trace and composer do not overflow · $lang', (t) async {
        final b = AgentBackend(language: lang);
        final script = Script();
        b.agentResponses.add(script.response);
        await pumpSession(t, b, options: HarnessOptions(language: lang, textScale: 2.0, size: size));
        await startAgent(t, agentTask(lang), allowWrite: true);
        script.send(agentScriptFrames(language: lang));
        await pumpFrames(t, 600);
        expect(t.takeException(), isNull);
        b.storeExchange();
        script.send(agentFinishFrames(language: lang));
        unawaited(script.close());
        await pumpFrames(t, 800);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('reduced motion: the trace is a static list', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b, options: const HarnessOptions(language: 'en', reducedMotion: true, size: Size(390, 2200)));
      await startAgent(t, agentTask('en'));
      script.send(agentScriptFrames());
      await t.pump();
      await t.pump();
      // Rows are fully present without any entrance animation.
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      expect(find.text('Setting tags'), findsOneWidget);
      script.send(agentFinishFrames());
      unawaited(script.close());
      await pumpFrames(t, 400);
    });
  });

  group('execution log', () {
    testWidgets('opens from a finished run and loads the run detail', (t) async {
      final b = AgentBackend();
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      await startAgent(t, agentTask('en'));
      b.storeExchange();
      script.send([...agentScriptFrames(), ...agentFinishFrames()]);
      unawaited(script.close());
      await pumpFrames(t, 800);

      await t.ensureVisible(find.byKey(const ValueKey('agent-log')));
      await t.tap(find.byKey(const ValueKey('agent-log')));
      await pumpFrames(t, 800);
      expect(find.byKey(const ValueKey('execution-log')), findsOneWidget);
      expect(b.adapter.requests.where((r) => r.path.endsWith('/agent/runs/$agentRunId')), hasLength(1));
      expect(find.text('TOOL ERROR'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
    });

    testWidgets('past agent answers carry the stamp and find their log through the runs list', (t) async {
      final b = AgentBackend(
        messages: [agentTaskMessageJson(), agentAnswerMessageJson()],
        runs: [
          agentRunJson(status: 'completed', steps: 3, tools: 4, durationMs: 6240, assistantMessageId: agentAnswerId),
        ],
      );
      await pumpSession(t, b);
      expect(find.text(agentAnswer('en')), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-stamp')), findsOneWidget);
      expect(find.text('4 TOOLS'), findsOneWidget);
      expect(find.text('6.2 s'), findsOneWidget);
      expect(find.text('CHANGE'), findsOneWidget, reason: 'permissions from the stored run');
      await t.ensureVisible(find.byKey(const ValueKey('agent-log')));
      await t.tap(find.byKey(const ValueKey('agent-log')));
      await pumpFrames(t, 800);
      expect(find.byKey(const ValueKey('execution-log')), findsOneWidget);
      expect(find.text('Model turn'.toUpperCase()), findsOneWidget);
    });

    testWidgets('a failed past agent answer retries as an agent run', (t) async {
      final b = AgentBackend(messages: [agentTaskMessageJson(), agentAnswerMessageJson(failed: true)]);
      final script = Script();
      b.agentResponses.add(script.response);
      await pumpSession(t, b);
      expect(find.byKey(const ValueKey('answer-failed-1')), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('retry-1')));
      await t.tap(find.byKey(const ValueKey('retry-1')));
      await pumpFrames(t, 300);
      expect(b.agentPosts, hasLength(1), reason: 'not a plain question');
      expect(b.adapter.requests.where((r) => r.path.endsWith('/messages')), isEmpty);
      script.send([...agentScriptFrames(), ...agentFinishFrames()]);
      unawaited(script.close());
      await pumpFrames(t, 600);
    });
  });

  group('export', () {
    testWidgets('exports through the API and shares the downloaded file', (t) async {
      final b = AgentBackend(analyses: [describeAnalysisJson(language: 'en')]);
      final sharer = _FakeSharer();
      await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 2400)),
        adapter: b.adapter,
        overrides: [fileSharerProvider.overrideWithValue(sharer)],
      );
      await pumpFrames(t, 600);
      await t.ensureVisible(find.bySemanticsLabel('Export'));
      await t.tap(find.bySemanticsLabel('Export'));
      await pumpFrames(t, 600);
      expect(find.byKey(const ValueKey('export-sheet')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('export-md')));
      await pumpFrames(t, 600);
      final req = b.adapter.requests.singleWhere((r) => r.path.endsWith('/export'));
      expect(req.queryParameters, {'format': 'md', 'analysis_id': 'an-1'});
      expect(sharer.shared.single.filename, 'plate-417.md');
      expect(sharer.shared.single.mimeType, 'text/markdown');
      expect(find.byKey(const ValueKey('export-sheet')), findsNothing);
    });
  });

  group('documents', () {
    final pdf = Uint8List.fromList([...'%PDF-1.7\n'.codeUnits, ...List.filled(64, 0x20)]);

    testWidgets('a PDF from the document picker uploads as multipart', (t) async {
      final b = AgentBackend();
      final source = _FakeSource(PickedImage(bytes: pdf, name: 'bill.pdf', mimeType: sniffMime(pdf)));
      await pumpHarness(
        t,
        const WorkspaceScreen(),
        options: const HarnessOptions(language: 'en'),
        adapter: b.adapter,
        overrides: [imageSourceProvider.overrideWithValue(source)],
      );
      await pumpFrames(t, 400);
      await t.ensureVisible(find.byKey(const ValueKey('action-document')));
      await t.tap(find.byKey(const ValueKey('action-document')));
      await pumpFrames(t, 400);
      expect(source.asked, CaptureSource.document);
      expect(source.maxBytes, 15728640, reason: 'limit from /capabilities');
      final upload = b.adapter.requests.singleWhere((r) => r.method == 'POST' && r.path == '/sessions');
      final form = upload.data as FormData;
      final file = form.files.single.value;
      expect(file.filename, 'bill.pdf');
      expect(file.contentType.toString(), 'application/pdf');
    });

    testWidgets('an oversize document is refused before any upload', (t) async {
      final b = AgentBackend();
      final source = _FakeSource(
        PickedImage(bytes: Uint8List(0), name: 'scan.pdf', mimeType: 'application/pdf', declaredSize: 40 << 20),
      );
      await pumpHarness(
        t,
        const WorkspaceScreen(),
        options: const HarnessOptions(language: 'en'),
        adapter: b.adapter,
        overrides: [imageSourceProvider.overrideWithValue(source)],
      );
      await pumpFrames(t, 400);
      await t.ensureVisible(find.byKey(const ValueKey('action-document')));
      await t.tap(find.byKey(const ValueKey('action-document')));
      await pumpFrames(t, 400);
      expect(b.adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(find.textContaining('15 MB'), findsWidgets);
    });
  });
}
