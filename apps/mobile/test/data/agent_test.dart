import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_vision_assistant/data/api/api_client.dart';
import 'package:ai_vision_assistant/data/api/sse.dart';
import 'package:ai_vision_assistant/data/api/token_store.dart';
import 'package:ai_vision_assistant/data/models/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

Map<String, dynamic> err(String code, String message) => {
  'error': {'code': code, 'message': message, 'details': null, 'request_id': 'req-$code'},
};

/// Splits [bytes] into chunks of [size] bytes (deliberately cutting UTF-8
/// sequences and line terminators).
Stream<List<int>> chunked(List<int> bytes, int size) async* {
  for (var i = 0; i < bytes.length; i += size) {
    yield bytes.sublist(i, i + size > bytes.length ? bytes.length : i + size);
  }
}

String fullScript({String language = 'en'}) =>
    [...agentScriptFrames(language: language), ...agentFinishFrames(language: language)].join();

void main() {
  group('DTOs', () {
    test('Capabilities carries agent; older servers without it mean unavailable', () {
      final live = Capabilities.fromJson(capabilitiesJson(agentMode: 'live'));
      expect(live.agent.mode, ProviderMode.live);
      expect(live.agent.model, 'qwen2.5:7b');
      expect(live.agentAvailable, isTrue);
      final none = Capabilities.fromJson(capabilitiesJson());
      expect(none.agent.mode, ProviderMode.unavailable);
      expect(none.agentAvailable, isFalse);
      expect(none.agent.note, isNotNull);
      final legacy = Capabilities.fromJson(capabilitiesJson()..remove('agent'));
      expect(legacy.agent.mode, ProviderMode.unavailable);
      expect(Capabilities.fromJson(live.toJson()).agent.mode, ProviderMode.live, reason: 'round-trips');
    });

    test('AgentRun parses every contract field', () {
      final r = AgentRun.fromJson(
        agentRunJson(status: 'step_limit', tools: 4, steps: 3, durationMs: 6240, assistantMessageId: agentAnswerId),
      );
      expect(r.id, agentRunId);
      expect(r.status, AgentRunStatus.stepLimit);
      expect(r.status.isTerminal, isTrue);
      expect(r.mode, ProviderMode.live);
      expect(r.permissions, containsAll(['read', 'analyze', 'write']));
      expect(r.canWrite, isTrue);
      expect(r.toolCallCount, 4);
      expect(r.duration, const Duration(milliseconds: 6240));
      expect(r.assistantMessageId, agentAnswerId);
      expect(r.completedAt, isNotNull);
      expect(AgentRun.fromJson(r.toJson()).toJson(), r.toJson());
    });

    test('AgentRun with a stored error', () {
      final r = AgentRun.fromJson(
        agentRunJson(status: 'failed', allowWrite: false, error: {'code': 'cancelled', 'message': 'The client disconnected.'}),
      );
      expect(r.status, AgentRunStatus.failed);
      expect(r.canWrite, isFalse);
      expect(r.error!.code, 'cancelled');
      expect(r.error!.apiCode, ApiErrorCode.unknown, reason: 'agent-only codes are kept raw');
    });

    test('AgentRunDetail parses the execution log', () {
      final d = AgentRunDetail.fromJson(agentRunDetailJson());
      expect(d.run.status, AgentRunStatus.completed);
      expect(d.steps, hasLength(6));
      expect(d.steps[1].type, 'tool_call');
      expect(d.steps[1].tool, 'read_text');
      expect(d.steps[2].durationMs, 812);
      expect(d.steps[4].data['code'], 'provider_unavailable');
    });

    test('events map from frames; unknown names are ignored', () {
      final started = AgentEvent.fromFrame('run_started', {
        'run': agentRunJson(),
        'user_message': agentTaskMessageJson(),
      })!;
      expect(started, isA<AgentRunStarted>());
      expect((started as AgentRunStarted).userMessage!.id, agentUserMessageId);

      final reply = AgentEvent.fromFrame('model_reply', {
        'step': 2,
        'tool_calls': [
          'read_text',
          {'name': 'compute'},
        ],
        'content': '',
      });
      expect((reply! as AgentModelReply).toolCalls, ['read_text', 'compute']);

      final call =
          AgentEvent.fromFrame('tool_call', {
                'step': 1,
                'id': 'c9',
                'name': 'zoom_and_read',
                'arguments': {'x': 0.1, 'y': 0.2, 'w': 0.3, 'h': 0.4},
              })!
              as AgentToolCall;
      expect(call.arguments['w'], 0.3);

      final result =
          AgentEvent.fromFrame('tool_result', {
                'step': 1,
                'id': 'c9',
                'name': 'zoom_and_read',
                'preview': 'x',
                'duplicate': true,
                'duration_ms': 12,
              })!
              as AgentToolResult;
      expect(result.duplicate, isTrue);
      expect(result.durationMs, 12);

      final toolErr =
          AgentEvent.fromFrame('tool_error', {
                'step': 1,
                'id': 'c9',
                'name': 'describe_image',
                'code': 'provider_unavailable',
                'message': 'No vision model.',
                'duration_ms': 3,
              })!
              as AgentToolError;
      expect(toolErr.code, 'provider_unavailable');

      final fin =
          AgentEvent.fromFrame('final', {
                'run': agentRunJson(status: 'completed', assistantMessageId: agentAnswerId),
                'assistant_message': agentAnswerMessageJson(),
              })!
              as AgentFinal;
      expect(fin.isTerminal, isTrue);
      expect(fin.assistantMessage!.isAgent, isTrue);

      final failed =
          AgentEvent.fromFrame('error', {
                'run': agentRunJson(status: 'failed'),
                'assistant_message': agentAnswerMessageJson(failed: true),
                'code': 'provider_error',
                'message': 'Bad output.',
              })!
              as AgentRunFailed;
      expect(failed.isTerminal, isTrue);
      expect(failed.assistantMessage!.isFailed, isTrue);

      expect(AgentEvent.fromFrame('progress', {'step': 1}), isNull);
    });

    test('CreateAgentRunRequest serialises allow_write explicitly', () {
      expect(const CreateAgentRunRequest(task: 't').toJson(), {'task': 't', 'allow_write': false});
      expect(const CreateAgentRunRequest(task: 't', language: AvaLanguage.ar, allowWrite: true).toJson(), {
        'task': 't',
        'language': 'ar',
        'allow_write': true,
      });
    });
  });

  group('SSE parser', () {
    test('dispatches on blank lines, joins data lines, ignores comments', () {
      final p = SseParser();
      final frames = p.add(': keep-alive\n\nevent: a\ndata: 1\ndata: 2\n\nid: 7\ndata:x\n\n');
      expect(frames.map((f) => (f.event, f.data)), [('a', '1\n2'), ('message', 'x')]);
      expect(frames.last.id, '7');
    });

    test('frames split at every possible point give identical results', () {
      const text = 'event: tool_call\r\ndata: {"a":1}\r\n\r\n: keep-alive\r\n\r\nevent: final\ndata: {"b":2}\n\n';
      final whole = SseParser().add(text).map((f) => '${f.event}|${f.data}').toList();
      expect(whole, ['tool_call|{"a":1}', 'final|{"b":2}']);
      for (var cut = 1; cut < text.length; cut++) {
        final p = SseParser();
        final out = [...p.add(text.substring(0, cut)), ...p.add(text.substring(cut))];
        expect(out.map((f) => '${f.event}|${f.data}').toList(), whole, reason: 'cut at $cut');
      }
    });

    test('a bare CR line ending and a CRLF split across chunks', () {
      final p = SseParser();
      expect(p.add('data: a\r'), isEmpty);
      expect(p.add('\n\r'), hasLength(1), reason: 'CRLF then a bare CR (blank line)');
    });

    test('an unterminated trailing frame is discarded', () {
      final p = SseParser();
      expect(p.add('event: final\ndata: {}'), isEmpty);
      expect(p.close(), isEmpty);
    });

    test('UTF-8 Arabic survives byte chunks that cut through characters', () async {
      final bytes = utf8.encode(fullScript(language: 'ar'));
      for (final size in [1, 2, 3, 5, 7, 64]) {
        final events = await decodeAgentEvents(chunked(bytes, size)).toList();
        expect(events, hasLength(13), reason: 'chunk size $size');
        final result = events.whereType<AgentToolResult>().first;
        expect(result.preview, contains('الاثنين — الاتصال بصانع الإطارات'));
        expect((events.last as AgentFinal).assistantMessage!.content, agentAnswer('ar'));
      }
    });

    test('malformed or non-object data is skipped, not fatal', () async {
      final text = 'event: tool_call\ndata: {not json\n\nevent: tool_call\ndata: [1]\n\nevent: tool_call\ndata: {"step":1}\n\n'
          '${sse('model_reply', {'step': 1, 'tool_calls': <String>[], 'content': ''})}';
      final events = await decodeAgentEvents(Stream.value(utf8.encode(text))).toList();
      expect(events.single, isA<AgentModelReply>());
    });
  });

  group('agent client', () {
    test('streams typed events with Bearer, mobile client and SSE accept headers', () async {
      final adapter = FakeAdapter(
        (o) => FakeResponse.stream(chunked(utf8.encode(fullScript()), 37)),
      );
      final api = fakeClient(adapter, access: 'tok');
      final events = await api
          .runAgent(sessionId, const CreateAgentRunRequest(task: 'Read it', language: AvaLanguage.en, allowWrite: true))
          .toList();
      expect(events.first, isA<AgentRunStarted>());
      expect(events.last, isA<AgentFinal>());
      expect(events.whereType<AgentToolCall>().map((e) => e.name), [
        'read_text',
        'zoom_and_read',
        'describe_image',
        'set_tags',
      ]);
      expect(events.whereType<AgentToolError>().single.code, 'provider_unavailable');
      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/sessions/$sessionId/agent/runs');
      expect(req.headers['Authorization'], 'Bearer tok');
      expect(req.headers['X-AVA-Client'], 'mobile');
      expect(req.headers['Accept'], 'text/event-stream');
      expect(req.responseType, ResponseType.stream);
      expect(req.data, {'task': 'Read it', 'language': 'en', 'allow_write': true});
    });

    test('401 refreshes once before streaming, then streams', () async {
      final tokens = MemoryTokenStore('refresh-0');
      final adapter = FakeAdapter((o) {
        if (o.path == '/auth/refresh') return FakeResponse(200, authJson(access: 'fresh', refresh: 'r2'));
        if (o.headers['Authorization'] == 'Bearer fresh') {
          return FakeResponse.stream(Stream.value(utf8.encode(fullScript())));
        }
        return FakeResponse(401, err('unauthorized', 'expired'));
      });
      final api = fakeClient(adapter, tokens: tokens, access: 'stale');
      final events = await api.runAgent(sessionId, const CreateAgentRunRequest(task: 't')).toList();
      expect(events.last, isA<AgentFinal>());
      expect(adapter.requests.where((r) => r.path == '/auth/refresh'), hasLength(1));
      expect(adapter.requests.where((r) => r.path.endsWith('/agent/runs')), hasLength(2));
      expect(await tokens.readRefreshToken(), 'r2');
    });

    Future<ApiException> failWith(FakeResponse r) async {
      final api = fakeClient(FakeAdapter((_) => r), access: 'a');
      try {
        await api.runAgent(sessionId, const CreateAgentRunRequest(task: 't')).drain<void>();
      } on ApiException catch (e) {
        return e;
      }
      fail('expected ApiException');
    }

    test('503 provider_unavailable envelope maps to the typed error', () async {
      final e = await failWith(FakeResponse(503, err('provider_unavailable', 'No agent model is configured.')));
      expect(e.code, ApiErrorCode.providerUnavailable);
      expect(e.message, 'No agent model is configured.');
      expect(e.requestId, 'req-provider_unavailable');
      expect(e.statusCode, 503);
    });

    test('404 and 429 (with Retry-After) map like any other call', () async {
      expect((await failWith(FakeResponse(404, err('not_found', 'Session not found')))).code, ApiErrorCode.notFound);
      final limited = await failWith(FakeResponse(429, err('rate_limited', 'Slow down'), {'retry-after': '42'}));
      expect(limited.code, ApiErrorCode.rateLimited);
      expect(limited.retryAfter, const Duration(seconds: 42));
    });

    test('refused connection maps to network', () async {
      expect((await failWith(const FakeResponse.connectionError())).code, ApiErrorCode.network);
    });

    test('connectivity loss mid-stream is a clear connection_lost error', () async {
      Stream<List<int>> broken() async* {
        yield utf8.encode(agentScriptFrames().take(4).join());
        throw const SocketException('Connection reset by peer');
      }

      final api = fakeClient(FakeAdapter((_) => FakeResponse.stream(broken())), access: 'a');
      final seen = <AgentEvent>[];
      Object? error;
      try {
        await for (final e in api.runAgent(sessionId, const CreateAgentRunRequest(task: 't'))) {
          seen.add(e);
        }
      } on ApiException catch (e) {
        error = e;
      }
      expect(seen.first, isA<AgentRunStarted>(), reason: 'events before the drop are delivered');
      expect(error, isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.connectionLost));
    });

    test('a stream that ends without final/error is connection_lost', () async {
      final e = await failWith(FakeResponse.stream(Stream.value(utf8.encode(agentScriptFrames().join()))));
      expect(e.code, ApiErrorCode.connectionLost);
    });

    test('cancelling ends the stream quietly', () async {
      final controller = StreamController<List<int>>();
      final api = fakeClient(FakeAdapter((_) => FakeResponse.stream(controller.stream)), access: 'a');
      final token = CancelToken();
      final seen = <AgentEvent>[];
      final done = api
          .runAgent(sessionId, const CreateAgentRunRequest(task: 't'), cancelToken: token)
          .listen(seen.add)
          .asFuture<void>();
      controller.add(utf8.encode(agentScriptFrames().first));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      token.cancel();
      await done; // no error
      expect(seen.single, isA<AgentRunStarted>());
      await controller.close();
    });

    test('runs list and run detail', () async {
      final adapter = FakeAdapter((o) {
        if (o.path.endsWith('/agent/runs')) {
          return FakeResponse(200, [agentRunJson(status: 'completed', assistantMessageId: agentAnswerId)]);
        }
        if (o.path.endsWith('/agent/runs/$agentRunId')) return FakeResponse(200, agentRunDetailJson());
        return const FakeResponse(404);
      });
      final api = fakeClient(adapter, access: 'a');
      final runs = await api.listAgentRuns(sessionId);
      expect(runs.single.assistantMessageId, agentAnswerId);
      final detail = await api.getAgentRun(sessionId, agentRunId);
      expect(detail.steps, hasLength(6));
    });
  });

  group('export', () {
    test('downloads the server file with its name and type', () async {
      final adapter = FakeAdapter(
        (o) => FakeResponse.bytes(
          Uint8List.fromList(utf8.encode('# Plate 417\n')),
          headers: {
            'content-type': 'text/markdown; charset=utf-8',
            'content-disposition': 'attachment; filename="plate-417.md"',
          },
        ),
      );
      final api = fakeClient(adapter, access: 'a');
      final file = await api.exportSession(sessionId, ExportFormat.md, analysisId: 'an-1');
      expect(file.filename, 'plate-417.md');
      expect(file.mimeType, 'text/markdown');
      expect(utf8.decode(file.bytes), '# Plate 417\n');
      final req = adapter.requests.single;
      expect(req.path, '/sessions/$sessionId/export');
      expect(req.queryParameters, {'format': 'md', 'analysis_id': 'an-1'});
    });

    test('error envelopes of byte responses are decoded', () async {
      final api = fakeClient(FakeAdapter((_) => FakeResponse(404, err('not_found', 'Session not found'))), access: 'a');
      await expectLater(
        api.exportSession(sessionId, ExportFormat.json),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', ApiErrorCode.notFound)
              .having((e) => e.message, 'message', 'Session not found'),
        ),
      );
    });

    test('Content-Disposition parsing (plain, RFC 5987, path stripping)', () {
      expect(filenameFromDisposition('attachment; filename="a b.txt"'), 'a b.txt');
      expect(filenameFromDisposition("attachment; filename*=UTF-8''%D9%84%D9%88%D8%AD%D8%A9.md"), 'لوحة.md');
      expect(filenameFromDisposition('attachment; filename="../../etc/passwd"'), 'passwd');
      expect(filenameFromDisposition(null), isNull);
    });
  });
}
