import 'dart:collection';
import 'dart:typed_data';

import 'api/api_client.dart';
import 'models/models.dart';

/// Authentication + account lifecycle. Owns token persistence via the client.
class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Stream<void> get sessionExpired => _api.sessionExpired;

  /// Restores a session from the stored refresh token, if any.
  Future<User?> restore() async {
    final ok = await _api.refresh();
    if (!ok) return null;
    return _api.me();
  }

  Future<User> signIn(String email, String password) async {
    final auth = await _api.login(LoginRequest(email: email.trim(), password: password));
    await _api.adopt(auth);
    return auth.user;
  }

  Future<User> signUp(String email, String password, {String? displayName, AvaLanguage? locale}) async {
    final auth = await _api.register(RegisterRequest(
      email: email.trim(),
      password: password,
      displayName: displayName?.trim(),
      locale: locale,
    ));
    await _api.adopt(auth);
    return auth.user;
  }

  Future<void> signOut() async {
    try {
      await _api.logout();
    } on ApiException {
      // Revocation is best effort; local tokens are cleared regardless.
    }
    await _api.forget();
  }

  Future<void> deleteAccount() async {
    await _api.deleteMe();
    await _api.forget();
  }

  Future<User> updateLocale(AvaLanguage locale) => _api.updateMe(locale: locale);
}

class CapabilitiesRepository {
  CapabilitiesRepository(this._api);
  final ApiClient _api;
  Future<Capabilities> fetch() => _api.capabilities();
}

/// Sessions, analyses and messages, plus a small in-memory image cache so the
/// freshly captured bytes can fly straight into the session (Hero) without a
/// round trip.
class SessionRepository {
  SessionRepository(this._api);
  final ApiClient _api;

  static const int _cacheSize = 40;
  final LinkedHashMap<String, Uint8List> _images = LinkedHashMap();

  Uint8List? cachedImage(String sessionId) {
    final hit = _images.remove(sessionId);
    if (hit != null) _images[sessionId] = hit;
    return hit;
  }

  void cacheImage(String sessionId, Uint8List bytes) {
    _images.remove(sessionId);
    _images[sessionId] = bytes;
    while (_images.length > _cacheSize) {
      _images.remove(_images.keys.first);
    }
  }

  Future<Uint8List> image(String sessionId) async {
    final hit = cachedImage(sessionId);
    if (hit != null) return hit;
    final bytes = await _api.sessionImage(sessionId);
    cacheImage(sessionId, bytes);
    return bytes;
  }

  Future<SessionDetail> create({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    AvaLanguage? language,
    void Function(int sent, int total)? onProgress,
  }) async {
    final detail = await _api.createSession(
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      language: language,
      onProgress: onProgress,
    );
    // The preview is a server derivative, but for raster uploads the local
    // bytes depict the same image and let the stage render instantly.
    if (mimeType.startsWith('image/')) cacheImage(detail.id, bytes);
    return detail;
  }

  Future<CursorPage<SessionSummary>> list({String? query, bool pinnedOnly = false, String? cursor}) =>
      _api.listSessions(q: query, pinned: pinnedOnly ? true : null, cursor: cursor);

  Future<SessionDetail> get(String id) => _api.getSession(id);

  Future<SessionSummary> setPinned(String id, bool pinned) => _api.updateSession(id, pinned: pinned);

  Future<void> delete(String id) async {
    await _api.deleteSession(id);
    _images.remove(id);
  }

  Future<Analysis> analyse(String id, AnalysisKind kind, AvaLanguage language) =>
      _api.createAnalysis(id, kind, language: language);

  Future<MessageExchange> ask(String id, String content, AvaLanguage language) =>
      _api.createMessage(id, content, language: language);
}
