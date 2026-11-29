import 'dart:async';
import 'dart:typed_data';

import 'package:ai_vision_assistant/data/api/token_store.dart';
import 'package:ai_vision_assistant/data/models/models.dart';
import 'package:ai_vision_assistant/features/workspace/image_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

Map<String, dynamic> err(String code, String message, {String? requestId}) => {
  'error': {'code': code, 'message': message, 'details': null, 'request_id': requestId},
};

void main() {
  group('error mapping', () {
    Future<ApiException> failWith(FakeResponse r) async {
      final api = fakeClient(FakeAdapter((_) => r), access: 'a');
      try {
        await api.getSession('x');
      } on ApiException catch (e) {
        return e;
      }
      fail('expected ApiException');
    }

    test('contract error body → code, message, request id', () async {
      final e = await failWith(FakeResponse(404, err('not_found', 'Session not found', requestId: 'r-1')));
      expect(e.code, ApiErrorCode.notFound);
      expect(e.message, 'Session not found');
      expect(e.requestId, 'r-1');
      expect(e.statusCode, 404);
    });

    test('429 carries Retry-After', () async {
      final e = await failWith(FakeResponse(429, err('rate_limited', 'slow down'), {'retry-after': '30'}));
      expect(e.code, ApiErrorCode.rateLimited);
      expect(e.retryAfter, const Duration(seconds: 30));
    });

    test('non-JSON 5xx falls back to the status code', () async {
      final e = await failWith(const FakeResponse(503));
      expect(e.code, ApiErrorCode.providerUnavailable);
    });

    test('connection failure maps to network', () async {
      final e = await failWith(const FakeResponse.connectionError());
      expect(e.code, ApiErrorCode.network);
    });

    test('409 on register is a conflict', () async {
      final api = fakeClient(FakeAdapter((_) => FakeResponse(409, err('conflict', 'exists'))));
      await expectLater(
        api.register(const RegisterRequest(email: 'a@b.co', password: '0123456789')),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.conflict)),
      );
    });
  });

  group('transport', () {
    test('every request identifies the mobile client; bearer only when authenticated', () async {
      final adapter = FakeAdapter(
        (o) =>
            o.path == '/capabilities' ? FakeResponse(200, capabilitiesJson()) : FakeResponse(200, sessionDetailJson()),
      );
      final api = fakeClient(adapter, access: 'tok');
      await api.capabilities();
      await api.getSession(sessionId);
      expect(adapter.requests.every((r) => r.headers['X-AVA-Client'] == 'mobile'), isTrue);
      expect(adapter.requests[0].headers.containsKey('Authorization'), isFalse, reason: 'public endpoint');
      expect(adapter.requests[1].headers['Authorization'], 'Bearer tok');
    });
  });

  group('refresh-retry', () {
    test('401 → refresh once → retry once with the new token; rotated token stored', () async {
      final tokens = MemoryTokenStore('refresh-0');
      var sessionCalls = 0;
      final adapter = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          expect(o.data, {'refresh_token': 'refresh-0'});
          return FakeResponse(200, authJson(access: 'access-NEW', refresh: 'refresh-ROTATED'));
        }
        sessionCalls++;
        if (o.headers['Authorization'] == 'Bearer access-NEW') return FakeResponse(200, sessionDetailJson());
        return FakeResponse(401, err('unauthorized', 'expired'));
      });
      final api = fakeClient(adapter, tokens: tokens, access: 'access-OLD');
      final s = await api.getSession(sessionId);
      expect(s.id, sessionId);
      expect(sessionCalls, 2);
      expect(adapter.requests.where((r) => r.path == '/auth/refresh'), hasLength(1));
      expect(await tokens.readRefreshToken(), 'refresh-ROTATED');
      expect(api.accessToken, 'access-NEW');
    });

    test('concurrent 401s share a single refresh', () async {
      final gate = Completer<void>();
      final adapter = FakeAdapter((o) async {
        if (o.path == '/auth/refresh') {
          await gate.future;
          return FakeResponse(200, authJson(access: 'fresh'));
        }
        return o.headers['Authorization'] == 'Bearer fresh'
            ? FakeResponse(200, sessionDetailJson())
            : FakeResponse(401, err('unauthorized', 'expired'));
      });
      final api = fakeClient(adapter, access: 'stale');
      final futures = [api.getSession('a'), api.getSession('b'), api.getSession('c')];
      await Future<void>.delayed(const Duration(milliseconds: 10));
      gate.complete();
      await Future.wait(futures);
      expect(adapter.requests.where((r) => r.path == '/auth/refresh'), hasLength(1));
    });

    test('retries only once: a second 401 surfaces as unauthorized', () async {
      final adapter = FakeAdapter(
        (o) => o.path == '/auth/refresh'
            ? FakeResponse(200, authJson(access: 'still-bad'))
            : FakeResponse(401, err('unauthorized', 'nope')),
      );
      final api = fakeClient(adapter, access: 'x');
      await expectLater(
        api.getSession('a'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.unauthorized)),
      );
      expect(adapter.requests.where((r) => r.path == '/sessions/a'), hasLength(2));
      expect(adapter.requests.where((r) => r.path == '/auth/refresh'), hasLength(1));
    });

    test('rejected refresh clears tokens and emits sessionExpired', () async {
      final tokens = MemoryTokenStore('revoked');
      final adapter = FakeAdapter((o) => FakeResponse(401, err('unauthorized', 'revoked')));
      final api = fakeClient(adapter, tokens: tokens, access: 'x');
      final expired = expectLater(api.sessionExpired, emits(null));
      await expectLater(api.getSession('a'), throwsA(isA<ApiException>()));
      await expired;
      expect(await tokens.readRefreshToken(), isNull);
      expect(api.hasAccessToken, isFalse);
    });

    test('offline refresh keeps the stored token (no forced sign-out)', () async {
      final tokens = MemoryTokenStore('keep-me');
      final adapter = FakeAdapter(
        (o) => o.path == '/auth/refresh'
            ? const FakeResponse.connectionError()
            : FakeResponse(401, err('unauthorized', 'expired')),
      );
      final api = fakeClient(adapter, tokens: tokens, access: 'x');
      await expectLater(api.getSession('a'), throwsA(isA<ApiException>()));
      expect(await tokens.readRefreshToken(), 'keep-me');
    });

    test('auth endpoints never trigger refresh', () async {
      final adapter = FakeAdapter((o) => FakeResponse(401, err('unauthorized', 'bad credentials')));
      final api = fakeClient(adapter);
      await expectLater(
        api.login(const LoginRequest(email: 'a@b.co', password: 'wrong')),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.unauthorized)),
      );
      expect(adapter.requests.where((r) => r.path == '/auth/refresh'), isEmpty);
    });

    test('multipart upload is rebuilt for the retry', () async {
      var uploads = 0;
      final adapter = FakeAdapter((o) {
        if (o.path == '/auth/refresh') return FakeResponse(200, authJson(access: 'new'));
        uploads++;
        expect(o.data, isA<FormData>());
        return o.headers['Authorization'] == 'Bearer new'
            ? FakeResponse(201, sessionDetailJson(analyses: [], messages: []))
            : FakeResponse(401, err('unauthorized', 'expired'));
      });
      final api = fakeClient(adapter, access: 'old');
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3]);
      final s = await api.createSession(bytes: png, filename: 'a.png', mimeType: 'image/png');
      expect(s.analyses, isEmpty);
      expect(uploads, 2);
      final first = adapter.requests.firstWhere((r) => r.path == '/sessions').data as FormData;
      final second = adapter.requests.lastWhere((r) => r.path == '/sessions').data as FormData;
      expect(identical(first, second), isFalse);
    });
  });

  group('upload validation', () {
    const limits = UploadLimits.defaults;
    PickedImage img(List<int> head, int size) => PickedImage(
      bytes: Uint8List.fromList([...head, ...List.filled(size, 0)]),
      name: 'x',
      mimeType: sniffMime(Uint8List.fromList(head + [0, 0, 0, 0, 0, 0, 0, 0])),
    );

    test('sniffs magic bytes', () {
      expect(sniffMime(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), 'image/jpeg');
      expect(sniffMime(Uint8List.fromList('RIFF0000WEBP'.codeUnits)), 'image/webp');
      expect(sniffMime(Uint8List.fromList('%PDF-1.7'.codeUnits)), 'application/pdf');
      expect(sniffMime(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
    });

    test('rejects oversize and unsupported files before upload', () {
      expect(validateUpload(img([0xFF, 0xD8, 0xFF], 10), limits), isNull);
      expect(validateUpload(img([0xFF, 0xD8, 0xFF], limits.maxUploadBytes + 1), limits), UploadRejection.tooLarge);
      expect(validateUpload(img('GIF89a'.codeUnits, 10), limits), UploadRejection.unsupportedType);
    });
  });
}
