import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';
import 'harness.dart';

/// A fake API with a scriptable agent endpoint and a session that changes
/// after a run (the server stores the task and the answer as messages).
class AgentBackend {
  AgentBackend({
    this.agentMode = 'live',
    this.language = 'en',
    List<Map<String, dynamic>>? messages,
    List<Map<String, dynamic>>? analyses,
    this.runs = const [],
  }) : messages = messages ?? [],
       analyses = analyses ?? [];

  final String agentMode;
  final String language;
  List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>> analyses;
  List<Map<String, dynamic>> runs;

  /// One response per agent POST, in order.
  final List<FakeResponse Function()> agentResponses = [];
  late final FakeAdapter adapter = FakeAdapter(_handle);

  List<RequestOptions> get agentPosts =>
      adapter.requests.where((r) => r.method == 'POST' && r.path.endsWith('/agent/runs')).toList();
  int get sessionReads => adapter.requests.where((r) => r.method == 'GET' && r.path == '/sessions/$sessionId').length;

  FutureOr<FakeResponse> _handle(RequestOptions o) {
    final p = o.path;
    if (p == '/capabilities') return FakeResponse(200, capabilitiesJson(agentMode: agentMode));
    if (p.endsWith('/image')) return FakeResponse.bytes(fixtureImage());
    if (o.method == 'POST' && p.endsWith('/agent/runs')) return agentResponses.removeAt(0)();
    if (p.endsWith('/agent/runs')) return FakeResponse(200, runs);
    if (p.endsWith('/agent/runs/$agentRunId')) return FakeResponse(200, agentRunDetailJson(language: language));
    if (p.endsWith('/export')) {
      return FakeResponse.bytes(
        Uint8List.fromList(utf8.encode('# Plate\n')),
        headers: {'content-type': 'text/markdown', 'content-disposition': 'attachment; filename="plate-417.md"'},
      );
    }
    if (p == '/sessions/$sessionId') {
      return FakeResponse(200, sessionDetailJson(analyses: analyses, messages: messages));
    }
    if (o.method == 'POST' && p == '/sessions') {
      // The request is what's under test; a refusal keeps the workspace in
      // place (no navigation, which needs the router).
      return const FakeResponse(503, {
        'error': {'code': 'internal_error', 'message': '', 'details': null, 'request_id': null},
      });
    }
    return const FakeResponse(404);
  }

  /// After a completed run the session holds the exchange.
  void storeExchange({bool failed = false}) {
    messages = [
      ...messages,
      agentTaskMessageJson(language: language),
      agentAnswerMessageJson(language: language, failed: failed),
    ];
    runs = [
      agentRunJson(
        language: language,
        status: failed ? 'failed' : 'completed',
        steps: 3,
        tools: 4,
        durationMs: 6240,
        assistantMessageId: agentAnswerId,
      ),
    ];
  }
}

/// Feeds SSE frames on demand.
class Script {
  final StreamController<List<int>> controller = StreamController<List<int>>();
  FakeResponse response() => FakeResponse.stream(controller.stream);
  void send(Iterable<String> frames) {
    for (final f in frames) {
      controller.add(utf8.encode(f));
    }
  }

  Future<void> close() => controller.close();
}



/// Starts an agent run from the session composer.
Future<void> startAgent(WidgetTester t, String task, {bool allowWrite = false}) async {
  await t.tap(find.byKey(const ValueKey('mode-agent')));
  await t.pump();
  if (allowWrite) {
    await t.tap(find.byKey(const ValueKey('agent-allow-write')));
    await t.pump();
  }
  await t.enterText(find.byKey(const ValueKey('composer')), task);
  await t.tap(find.byKey(const ValueKey('composer-send')));
  await pumpFrames(t, 300);
}
