// Regression tests for the remediation findings R01 (account isolation),
// R03 (history races), R04 (offline restore) and R08 (bounded image memory).
import 'dart:async';
import 'dart:typed_data';

import 'package:ai_vision_assistant/app.dart';
import 'package:ai_vision_assistant/data/api/api_client.dart';
import 'package:ai_vision_assistant/data/api/token_store.dart';
import 'package:ai_vision_assistant/data/image_cache.dart';
import 'package:ai_vision_assistant/data/models/models.dart';
import 'package:ai_vision_assistant/data/providers.dart';
import 'package:ai_vision_assistant/data/repositories.dart';
import 'package:ai_vision_assistant/features/auth/auth_controller.dart';
import 'package:ai_vision_assistant/features/history/history_controller.dart';
import 'package:ai_vision_assistant/features/session/speech_service.dart';
import 'package:ai_vision_assistant/features/settings/settings_screen.dart';
import 'package:ai_vision_assistant/features/workspace/image_source.dart';
import 'package:ai_vision_assistant/features/workspace/workspace_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

Map<String, dynamic> authFor(String who) => {
  ...authJson(access: 'access-$who', refresh: 'refresh-$who'),
  'user': {...userJson(locale: 'en'), 'id': 'user-$who', 'email': '$who@example.org'},
};

Map<String, dynamic> errorBody(String code) => {
  'error': {'code': code, 'message': code, 'details': null, 'request_id': 'req-1'},
};

/// Two accounts, `a` and `b`; everything else is answered by [other].
class Accounts {
  Accounts({this.other, String? stored, this.logout, this.refresh}) : tokens = MemoryTokenStore(stored);

  FakeHandler? other;
  FutureOr<FakeResponse> Function()? logout;
  FutureOr<FakeResponse> Function()? refresh;
  final MemoryTokenStore tokens;
  int releases = 0;
  final speech = FakeSpeech();
  late final FakeAdapter adapter = FakeAdapter(_handle);

  FutureOr<FakeResponse> _handle(RequestOptions o) {
    switch (o.path) {
      case '/auth/login':
        final email = (o.data as Map)['email'] as String;
        return FakeResponse(200, authFor(email.split('@').first));
      case '/auth/refresh':
        return refresh?.call() ?? FakeResponse(200, authFor('a'));
      case '/auth/logout':
        return logout?.call() ?? const FakeResponse(204);
      case '/me':
        return FakeResponse(200, authFor('a')['user']);
      case '/capabilities':
        return FakeResponse(200, capabilitiesJson());
    }
    return other?.call(o) ?? const FakeResponse(200, {'items': <Object>[], 'next_cursor': null});
  }

  Future<ProviderContainer> container({ImageSourceService? source}) async {
    SharedPreferences.setMockInitialValues({'ava.lang': 'en', 'ava.motion': 'on'});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(fakeClient(adapter, tokens: tokens)),
        speechServiceProvider.overrideWithValue(speech),
        decodedImageReleaseProvider.overrideWithValue(() => releases++),
        if (source != null) imageSourceProvider.overrideWithValue(source),
      ],
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);
    return c;
  }
}

class _Source implements ImageSourceService {
  @override
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes}) async => picture('private-of-a.png');
}

PickedImage picture(String name) => PickedImage(bytes: fixtureImage(), name: name, mimeType: 'image/png');

SessionRepository repoWith(FakeHandler handler, {int cacheBytes = 1000}) =>
    SessionRepository(fakeClient(FakeAdapter(handler), access: 'x'), cacheBytes: cacheBytes);

FakeResponse listing(List<Map<String, dynamic>> items, {String? next}) =>
    FakeResponse(200, {'items': items, 'next_cursor': next});

/// Lets everything already unblocked run to completion (used before checking
/// that something did *not* happen).
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

/// Waits for an event instead of a fixed time, so a busy machine can't fail it.
Future<void> until(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 10)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  setUpAll(loadAvaFonts);

  group('R01 account isolation', () {
    test("A's failed upload, retry and cached images are gone for B", () async {
      final uploads = <RequestOptions>[];
      final world = Accounts(
        other: (o) {
          if (o.method == 'POST' && o.path == '/sessions') {
            uploads.add(o);
            return FakeResponse(500, errorBody('internal_error'));
          }
          return listing([]);
        },
      );
      final c = await world.container();
      await c.read(authControllerProvider.future);
      final auth = c.read(authControllerProvider.notifier);
      final sub = c.listen(workspaceControllerProvider, (_, _) {});
      addTearDown(sub.close);

      await auth.signIn('a@example.org', 'x');
      final repoA = c.read(sessionRepositoryProvider)..cacheImage('s1', Uint8List(10));
      await c.read(workspaceControllerProvider.notifier).upload(picture('private-of-a.png'));
      expect(c.read(workspaceControllerProvider).canRetryUpload, isTrue);

      await auth.signOut();
      expect(world.speech.speaking.value, isFalse);
      expect(world.releases, greaterThan(0), reason: 'decoded images are dropped');
      expect(repoA.cachedImage('s1'), isNull);

      await auth.signIn('b@example.org', 'x');
      final draft = c.read(workspaceControllerProvider);
      expect(draft.phase, WorkspacePhase.idle);
      expect(draft.picked, isNull);
      expect(draft.canRetryUpload, isFalse);
      expect(c.read(sessionRepositoryProvider), isNot(same(repoA)));
      expect(c.read(sessionRepositoryProvider).cachedImage('s1'), isNull);
      expect(uploads, hasLength(1));
    });

    test("A's upload that answers after B signed in changes nothing for B", () async {
      final late = Completer<FakeResponse>();
      final world = Accounts(other: (o) => o.method == 'POST' ? late.future : listing([]));
      final c = await world.container();
      await c.read(authControllerProvider.future);
      final auth = c.read(authControllerProvider.notifier);
      final seen = <WorkspaceState>[];
      await auth.signIn('a@example.org', 'x');
      final sub = c.listen(workspaceControllerProvider, (_, s) => seen.add(s));
      addTearDown(sub.close);
      final repoA = c.read(sessionRepositoryProvider);
      final upload = c.read(workspaceControllerProvider.notifier).upload(picture('private-of-a.png'));
      await until(() => world.adapter.requests.any((r) => r.path == '/sessions' && r.method == 'POST'));
      expect(c.read(workspaceControllerProvider).phase, WorkspacePhase.uploading);

      await auth.signOut();
      await auth.signIn('b@example.org', 'x');
      seen.clear();
      late.complete(FakeResponse(201, sessionDetailJson(title: 'A private title')));
      await upload;
      await settle();

      expect(seen, isEmpty);
      expect(c.read(workspaceControllerProvider).session, isNull);
      expect(repoA.cache.length, 0, reason: 'a closed cache refuses late writes');
      expect(c.read(sessionRepositoryProvider).cache.length, 0);
    });

    test("a slow sign-out of A never wipes B's credentials", () async {
      final slow = Completer<FakeResponse>();
      final world = Accounts(logout: () => slow.future);
      final c = await world.container();
      await c.read(authControllerProvider.future);
      final auth = c.read(authControllerProvider.notifier);
      await auth.signIn('a@example.org', 'x');
      final leaving = auth.signOut();
      await until(() => world.adapter.requests.any((r) => r.path == '/auth/logout'));
      expect(await world.tokens.readRefreshToken(), isNull, reason: 'local tokens go first');

      await auth.signIn('b@example.org', 'x');
      slow.complete(const FakeResponse(204));
      await leaving;
      expect(await world.tokens.readRefreshToken(), 'refresh-b');
      expect(c.read(apiClientProvider).accessToken, 'access-b');
      expect(
        world.adapter.requests.singleWhere((r) => r.path == '/auth/logout').data,
        {'refresh_token': 'refresh-a'},
      );
    });

    test('a token refresh that answers after sign-out does not sign A back in', () async {
      final slow = Completer<FakeResponse>();
      final tokens = MemoryTokenStore('refresh-a');
      final api = fakeClient(
        FakeAdapter((o) => o.path == '/auth/refresh' ? slow.future : const FakeResponse(204)),
        tokens: tokens,
      );
      final refresh = api.refreshOutcome();
      await settle();
      await api.logout();
      slow.complete(FakeResponse(200, authFor('a')));
      expect((await refresh).ok, isFalse);
      expect(await tokens.readRefreshToken(), isNull);
      expect(api.hasAccessToken, isFalse);
    });

    testWidgets("on screen: B never sees A's failed image or its retry", (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final world = Accounts(
        other: (o) => o.method == 'POST' ? FakeResponse(500, errorBody('internal_error')) : listing([]),
      );
      final c = await world.container(source: _Source());
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const AvaApp()));
      await pumpFrames(t, 600);

      Future<void> signIn(String who) async {
        await t.enterText(find.byKey(const ValueKey('auth-email')), '$who@example.org');
        await t.enterText(find.byKey(const ValueKey('auth-password')), '0123456789');
        await t.tap(find.byKey(const ValueKey('auth-submit')));
        await pumpFrames(t, 900);
      }

      await signIn('a');
      await t.tap(find.byKey(const ValueKey('action-library')));
      await pumpFrames(t, 600);
      expect(find.byKey(const ValueKey('upload-failure')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('nav-settings')));
      await pumpFrames(t, 400);
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('settings-sign-out')),
        200,
        scrollable: find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first,
      );
      await pumpFrames(t, 200);
      await t.tap(find.byKey(const ValueKey('settings-sign-out')));
      await pumpFrames(t, 900);
      expect(find.byKey(const ValueKey('auth-submit')), findsOneWidget);

      await signIn('b');
      expect(find.byKey(const ValueKey('action-capture')), findsOneWidget);
      expect(find.byKey(const ValueKey('upload-failure')), findsNothing);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('R04 offline restore', () {
    test('an unreachable server keeps the credentials and retry needs no password', () async {
      var online = false;
      final world = Accounts(
        stored: 'refresh-0',
        refresh: () => online ? FakeResponse(200, authFor('a')) : const FakeResponse.connectionError(),
      );
      final c = await world.container();
      expect(await c.read(authControllerProvider.future), isA<RestoreUnavailable>());
      expect(await world.tokens.readRefreshToken(), 'refresh-0');
      expect(c.read(currentIdentityProvider), isNull, reason: 'nothing private before confirmation');

      final auth = c.read(authControllerProvider.notifier);
      await auth.retryRestore();
      expect(c.read(authControllerProvider).value, isA<RestoreUnavailable>());
      expect(await world.tokens.readRefreshToken(), 'refresh-0');

      online = true;
      await auth.retryRestore();
      expect(c.read(currentIdentityProvider), 'user-a');
    });

    test('a 5xx is "unavailable", not "signed out"; a 401 is "expired"', () async {
      final down = Accounts(stored: 'r', refresh: () => FakeResponse(503, errorBody('provider_unavailable')));
      expect(await (await down.container()).read(authControllerProvider.future), isA<RestoreUnavailable>());
      expect(await down.tokens.readRefreshToken(), 'r');

      final revoked = Accounts(stored: 'r', refresh: () => FakeResponse(401, errorBody('unauthorized')));
      final state = await (await revoked.container()).read(authControllerProvider.future);
      expect(state, isA<SignedOut>().having((s) => s.expired, 'expired', isTrue));
      expect(await revoked.tokens.readRefreshToken(), isNull);
    });

    test('"use another account" forgets the stored session on this device', () async {
      final world = Accounts(stored: 'r', refresh: () => const FakeResponse.connectionError());
      final c = await world.container();
      await c.read(authControllerProvider.future);
      await c.read(authControllerProvider.notifier).forgetStoredSession();
      expect(c.read(authControllerProvider).value, isA<SignedOut>());
      expect(await world.tokens.readRefreshToken(), isNull);
    });

    testWidgets('on screen: offline start shows retry, then the workspace', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      var online = false;
      final world = Accounts(
        stored: 'refresh-0',
        refresh: () => online ? FakeResponse(200, authFor('a')) : const FakeResponse.connectionError(),
      );
      final c = await world.container();
      await t.pumpWidget(UncontrolledProviderScope(container: c, child: const AvaApp()));
      await pumpFrames(t, 900);
      expect(find.byKey(const ValueKey('restore-retry')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-password')), findsNothing);
      online = true;
      await t.tap(find.byKey(const ValueKey('restore-retry')));
      await pumpFrames(t, 900);
      expect(find.byKey(const ValueKey('action-capture')), findsOneWidget);
    });
  });

  group('R03 history races', () {
    late List<(RequestOptions, Completer<FakeResponse>)> calls;
    late ProviderContainer c;
    late SessionRepository repo;

    Future<HistoryController> start({required FakeResponse first}) async {
      calls = [];
      repo = repoWith((o) {
        if (o.method == 'PATCH') {
          final id = o.path.split('/').last;
          final base = [for (var i = 1; i < 9; i++) summaryJson(i)].firstWhere((s) => s['id'] == id);
          return FakeResponse(200, {...base, ...(o.data as Map).cast<String, dynamic>()});
        }
        if (o.method == 'DELETE') return const FakeResponse(204);
        final done = Completer<FakeResponse>();
        calls.add((o, done));
        return done.future;
      });
      c = ProviderContainer(
        overrides: [sessionRepositoryProvider.overrideWithValue(repo)],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      final sub = c.listen(historyControllerProvider, (_, _) {});
      addTearDown(sub.close);
      await until(() => calls.isNotEmpty);
      calls.single.$2.complete(first);
      await c.read(historyControllerProvider.future);
      return c.read(historyControllerProvider.notifier);
    }

    List<String> titles() => [for (final s in c.read(historyControllerProvider).requireValue.items) s.title];
    String id(int i) => summaryJson(i)['id'] as String;

    test('answers that arrive in the wrong order never replace the latest filter', () async {
      final ctrl = await start(first: listing([summaryJson(1)]));
      unawaited(ctrl.search('bill'));
      await until(() => calls.length == 2);
      unawaited(ctrl.search('sign'));
      await until(() => calls.length == 3);
      expect(calls.map((x) => x.$1.queryParameters['q']), [null, 'bill', 'sign']);
      calls[2].$2.complete(listing([summaryJson(3, title: 'Sign')]));
      await until(() => titles().contains('Sign'));
      calls[1].$2.complete(listing([summaryJson(2, title: 'Bill')]));
      await settle();
      expect(titles(), ['Sign']);
      expect(c.read(historyControllerProvider).requireValue.reloading, isFalse);
    });

    test('a late "load more" of the old filter is dropped and the cursor resets', () async {
      final ctrl = await start(first: listing([summaryJson(1)], next: 'cursor-old'));
      unawaited(ctrl.loadMore());
      await until(() => calls.length == 2);
      unawaited(ctrl.setPinnedOnly(true));
      await until(() => calls.length == 3);
      expect(calls[2].$1.queryParameters.containsKey('cursor') && calls[2].$1.queryParameters['cursor'] != null, isFalse);
      calls[2].$2.complete(listing([summaryJson(4, pinned: true, title: 'Pinned one')]));
      await until(() => titles().contains('Pinned one'));
      calls[1].$2.complete(listing([summaryJson(2, title: 'Old page two')], next: 'cursor-older'));
      await settle();
      expect(titles(), ['Pinned one']);
      expect(c.read(historyControllerProvider).requireValue.hasMore, isFalse);
    });

    test('rows that appear on two pages are listed once', () async {
      final ctrl = await start(first: listing([summaryJson(1), summaryJson(2)], next: 'n'));
      unawaited(ctrl.loadMore());
      await until(() => calls.length == 2);
      calls[1].$2.complete(listing([summaryJson(2), summaryJson(3)]));
      await until(() => titles().length > 2);
      expect(titles(), ['Plate 1', 'Plate 2', 'Plate 3']);
    });

    test('rename, delete and unpin done on the detail screen reach the list', () async {
      final ctrl = await start(first: listing([summaryJson(1), summaryJson(2)]));
      await repo.rename(id(1), 'Renamed');
      expect(titles(), ['Renamed', 'Plate 2']);
      await repo.delete(id(2));
      expect(titles(), ['Renamed']);

      unawaited(ctrl.setPinnedOnly(true));
      await until(() => calls.length == 2);
      calls[1].$2.complete(listing([summaryJson(3, pinned: true), summaryJson(4, pinned: true)]));
      await until(() => titles().contains('Plate 4'));
      await repo.setPinned(id(3), false);
      expect(titles(), ['Plate 4'], reason: 'unpinned rows leave the Pinned filter');
    });
  });

  group('R08 image memory', () {
    test('stays within the byte budget and evicts least recently used first', () {
      final cache = ByteLruCache(maxBytes: 100);
      cache
        ..put('a', Uint8List(40))
        ..put('b', Uint8List(40))
        ..get('a')
        ..put('c', Uint8List(40));
      expect(cache.keys, ['a', 'c']);
      expect(cache.bytes, 80);
      cache.put('huge', Uint8List(90));
      expect(cache.contains('huge'), isFalse);
      cache.put('a', Uint8List(10));
      expect(cache.bytes, 50, reason: 'replacing an entry does not double-count');
    });

    test('lists ask for thumbnails; closing the repository empties it for good', () async {
      final asked = <Object?>[];
      final repo = repoWith((o) {
        asked.add(o.queryParameters['variant']);
        return FakeResponse.bytes(Uint8List(30));
      });
      await repo.thumb('s1');
      await repo.thumb('s1');
      expect(asked, ['thumb'], reason: 'the second read is a cache hit');
      repo.dispose();
      expect(repo.cache.bytes, 0);
      await repo.thumb('s1');
      expect(repo.cache.bytes, 0);
    });

    test('deleting a session drops all of its cached pages', () async {
      final repo = repoWith((o) => o.method == 'DELETE' ? const FakeResponse(204) : FakeResponse.bytes(Uint8List(5)));
      await repo.page('s1', 1);
      await repo.page('s1', 2);
      await repo.page('s2', 1);
      await repo.delete('s1');
      expect(repo.cache.length, 1);
    });
  });

  test('refresh outcomes keep "offline" and "rejected" apart', () async {
    final api = fakeClient(FakeAdapter((_) => const FakeResponse.connectionError()));
    expect((await api.refreshOutcome()).status, RefreshStatus.unavailable);
    expect((await api.refreshOutcome()).error?.code, ApiErrorCode.network);
  });
}
