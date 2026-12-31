import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;

import 'api/api_client.dart';
import 'image_cache.dart';
import 'models/models.dart';

/// Authentication + account lifecycle. Owns token persistence via the client.
class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Stream<void> get sessionExpired => _api.sessionExpired;

  /// Restores a session from the stored refresh token (R04). Distinguishes
  /// "no credentials", "credentials rejected" and "server unreachable" — the
  /// last keeps the stored token so the user can retry without a password.
  Future<RestoreResult> restore() async {
    final outcome = await _api.refreshOutcome();
    switch (outcome.status) {
      case RefreshStatus.noCredentials:
        return const RestoreResult.noCredentials();
      case RefreshStatus.rejected:
        return const RestoreResult.rejected();
      case RefreshStatus.unavailable:
        return RestoreResult.unavailable(outcome.error!);
      case RefreshStatus.refreshed:
        try {
          return RestoreResult.restored(await _api.me());
        } on ApiException catch (e) {
          if (e.isAuth) {
            await _api.forget();
            return const RestoreResult.rejected();
          }
          return RestoreResult.unavailable(e);
        }
    }
  }

  Future<RecoveryAccepted> requestPasswordReset(String email) => _api.requestPasswordReset(email);

  Future<void> confirmPasswordReset({required String token, required String password}) =>
      _api.confirmPasswordReset(token: token, password: password);

  Future<RecoveryAccepted> requestEmailVerification() => _api.requestEmailVerification();

  Future<void> confirmEmailVerification(String token) => _api.confirmEmailVerification(token);

  Future<User> me() => _api.me();

  Future<User> signIn(String email, String password) async {
    final auth = await _api.login(LoginRequest(email: email.trim(), password: password));
    await _api.adopt(auth);
    return auth.user;
  }

  Future<User> signUp(String email, String password, {String? displayName, AvaLanguage? locale}) async {
    final auth = await _api.register(
      RegisterRequest(email: email.trim(), password: password, displayName: displayName?.trim(), locale: locale),
    );
    await _api.adopt(auth);
    return auth.user;
  }

  /// Forgets the stored credentials on this device without contacting the
  /// server (used when the server cannot be reached).
  Future<void> forgetLocally() => _api.forget();

  Future<void> signOut() async {
    try {
      await _api.logout();
    } on ApiException {
      // Revocation is best effort; the local tokens are already gone.
    }
  }

  Future<void> deleteAccount() async {
    await _api.deleteMe();
    await _api.forget();
  }

  Future<User> updateLocale(AvaLanguage locale) => _api.updateMe(locale: locale);
}

enum RestoreStatus { restored, noCredentials, rejected, unavailable }

class RestoreResult {
  const RestoreResult.restored(User this.user) : status = RestoreStatus.restored, error = null;
  const RestoreResult.noCredentials() : status = RestoreStatus.noCredentials, user = null, error = null;
  const RestoreResult.rejected() : status = RestoreStatus.rejected, user = null, error = null;
  const RestoreResult.unavailable(ApiException this.error) : status = RestoreStatus.unavailable, user = null;

  final RestoreStatus status;
  final User? user;
  final ApiException? error;
}

class CapabilitiesRepository {
  CapabilitiesRepository(this._api);
  final ApiClient _api;
  Future<Capabilities> fetch() => _api.capabilities();
}

/// Something changed a session outside the list that shows it (R03): the
/// detail screen pinned, renamed or deleted it, or an agent run retitled it.
sealed class SessionChange {
  const SessionChange(this.id);
  final String id;
}

class SessionDeleted extends SessionChange {
  const SessionDeleted(super.id);
}

class SessionUpdated extends SessionChange {
  SessionUpdated(this.summary) : super(summary.id);
  final SessionSummary summary;
}

/// Synchronous broadcast of [SessionChange]s, scoped to one identity.
class SessionChanges {
  final StreamController<SessionChange> _c = StreamController<SessionChange>.broadcast(sync: true);
  Stream<SessionChange> get stream => _c.stream;
  void emit(SessionChange change) {
    if (!_c.isClosed) _c.add(change);
  }

  void close() => _c.close();
}

/// Image variants kept in the repository's byte-bounded cache.
enum ImageVariant {
  preview('preview'),
  thumb('thumb');

  const ImageVariant(this.wire);
  final String wire;
}

/// Sessions, analyses and messages, plus a byte-bounded, identity-scoped
/// image cache (R08). One instance exists per signed-in identity; [dispose]
/// (on sign-out / account switch) empties the cache and makes late responses
/// unable to write to it.
class SessionRepository {
  SessionRepository(this._api, {int cacheBytes = defaultCacheBytes, SessionChanges? changes})
    : cache = ByteLruCache(maxBytes: cacheBytes),
      changes = changes ?? SessionChanges();

  /// 32 MiB of encoded previews and thumbnails.
  static const int defaultCacheBytes = 32 * 1024 * 1024;

  final ApiClient _api;
  final ByteLruCache cache;
  final SessionChanges changes;

  static String _key(String sessionId, ImageVariant v, [int page = 1]) => '$sessionId/p$page/${v.wire}';

  Uint8List? cachedImage(String sessionId) => cache.get(_key(sessionId, ImageVariant.preview));

  void cacheImage(String sessionId, Uint8List bytes) => cache.put(_key(sessionId, ImageVariant.preview), bytes);

  /// Stage preview (`variant=preview`).
  Future<Uint8List> image(String sessionId) => page(sessionId, 1, variant: ImageVariant.preview);

  /// List thumbnail (`variant=thumb`, JPEG ≤320 px). A preview already in
  /// memory is reused instead of fetching a smaller copy of the same image.
  Future<Uint8List> thumb(String sessionId) => page(sessionId, 1, variant: ImageVariant.thumb);

  /// A page image. Page 1 uses the session image endpoint (identical to page
  /// 1 for documents, and the only page of an image); later pages use
  /// `GET /sessions/{id}/pages/{n}/image` (v1.2).
  Future<Uint8List> page(String sessionId, int page, {ImageVariant variant = ImageVariant.preview}) async {
    final key = _key(sessionId, variant, page);
    final hit = cache.get(key);
    if (hit != null) return hit;
    if (variant == ImageVariant.thumb) {
      final full = cache.get(_key(sessionId, ImageVariant.preview, page));
      if (full != null) return full;
    }
    final bytes = page == 1
        ? await _api.sessionImage(sessionId, variant: variant.wire)
        : await _api.pageImage(sessionId, page, variant: variant.wire);
    cache.put(key, bytes);
    return bytes;
  }

  Future<SessionDetail> create({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    AvaLanguage? language,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final detail = await _api.createSession(
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      language: language,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    // The preview is a server derivative, but for raster uploads the local
    // bytes depict the same image and let the stage render instantly.
    if (mimeType.startsWith('image/')) cacheImage(detail.id, bytes);
    return detail;
  }

  Future<CursorPage<SessionSummary>> list({String? query, bool pinnedOnly = false, String? cursor}) =>
      _api.listSessions(q: query, pinned: pinnedOnly ? true : null, cursor: cursor);

  Future<SessionDetail> get(String id) => _api.getSession(id);

  Future<SessionSummary> setPinned(String id, bool pinned) async {
    final s = await _api.updateSession(id, pinned: pinned);
    changes.emit(SessionUpdated(s));
    return s;
  }

  Future<SessionSummary> rename(String id, String title) async {
    final s = await _api.updateSession(id, title: title.trim());
    changes.emit(SessionUpdated(s));
    return s;
  }

  Future<void> delete(String id) async {
    await _api.deleteSession(id);
    cache.removeWhere((k) => k.startsWith('$id/'));
    changes.emit(SessionDeleted(id));
  }

  Future<ExportedFile> export(String id, ExportFormat format, {String? analysisId}) =>
      _api.exportSession(id, format, analysisId: analysisId);

  Future<Analysis> analyse(String id, AnalysisKind kind, AvaLanguage language) =>
      _api.createAnalysis(id, kind, language: language);

  Future<MessageExchange> ask(String id, String content, AvaLanguage language) =>
      _api.createMessage(id, content, language: language);

  void dispose() {
    cache.close();
    changes.close();
  }
}

/// Agent runs (v1.1): streaming run, recent runs, execution log.
class AgentRepository {
  AgentRepository(this._api);
  final ApiClient _api;

  Stream<AgentEvent> run(
    String sessionId, {
    required String task,
    required AvaLanguage language,
    required bool allowWrite,
    CancelToken? cancelToken,
  }) => _api.runAgent(
    sessionId,
    CreateAgentRunRequest(task: task, language: language, allowWrite: allowWrite),
    cancelToken: cancelToken,
  );

  Future<List<AgentRun>> list(String sessionId) => _api.listAgentRuns(sessionId);

  Future<AgentRunDetail> detail(String sessionId, String runId) => _api.getAgentRun(sessionId, runId);

  /// The run that produced an assistant message (matched via the list).
  Future<AgentRun?> runForMessage(String sessionId, String assistantMessageId) async {
    final runs = await list(sessionId);
    for (final r in runs) {
      if (r.assistantMessageId == assistantMessageId) return r;
    }
    return null;
  }
}
