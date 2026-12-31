import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../models/models.dart';
import 'sse.dart';
import 'token_store.dart';

const _kNoAuth = 'ava.noAuth';
const _kRetried = 'ava.retried';
const _kBodyFactory = 'ava.bodyFactory';

/// Maps any transport/HTTP failure into the single [ApiException] type.
ApiException mapDioException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return ApiException(code: ApiErrorCode.timeout, message: e.message ?? 'timeout');
    case DioExceptionType.connectionError:
      return ApiException(code: ApiErrorCode.network, message: e.message ?? 'network');
    case DioExceptionType.cancel:
      return const ApiException(code: ApiErrorCode.cancelled, message: 'cancelled');
    case DioExceptionType.badCertificate:
      return ApiException(code: ApiErrorCode.network, message: e.message ?? 'bad certificate');
    case DioExceptionType.badResponse:
    case DioExceptionType.unknown:
      final response = e.response;
      if (response == null) {
        return ApiException(code: ApiErrorCode.network, message: e.message ?? 'network');
      }
      return mapErrorResponse(response);
  }
}

ApiException mapErrorResponse(Response<dynamic> response) {
  final status = response.statusCode;
  ErrorBody? body;
  final data = _decodeErrorData(response.data);
  if (data is Map && data['error'] is Map) {
    try {
      body = ErrorBody.fromJson(asJson(data['error']));
    } on Object {
      body = null;
    }
  }
  final retryHeader = response.headers.value('retry-after');
  final retrySeconds = retryHeader == null ? null : int.tryParse(retryHeader.trim());
  final code = (body == null || body.code == ApiErrorCode.unknown) ? ApiErrorCode.fromStatus(status) : body.code;
  return ApiException(
    code: code,
    message: body?.message ?? 'HTTP $status',
    statusCode: status,
    requestId: body?.requestId ?? response.headers.value('x-request-id'),
    retryAfter: retrySeconds == null ? null : Duration(seconds: retrySeconds),
    details: body?.details,
  );
}

/// Error bodies of `bytes`/`plain` requests arrive undecoded.
Object? _decodeErrorData(Object? data) {
  try {
    if (data is List<int>) return jsonDecode(utf8.decode(data, allowMalformed: true));
    if (data is String && data.trimLeft().startsWith('{')) return jsonDecode(data);
  } on FormatException {
    return null;
  }
  return data;
}

/// Reads the (small) error body of a `ResponseType.stream` request so the
/// contract error envelope can be mapped like any other response.
Future<ApiException> mapStreamedDioException(DioException e) async {
  final response = e.response;
  final data = response?.data;
  if (response != null && data is ResponseBody) {
    Object? decoded;
    try {
      final text = await utf8.decodeStream(data.stream).timeout(const Duration(seconds: 5));
      decoded = text.isEmpty ? null : jsonDecode(text);
    } on Object {
      decoded = null;
    }
    return mapErrorResponse(
      Response<dynamic>(
        requestOptions: response.requestOptions,
        statusCode: response.statusCode,
        headers: response.headers,
        data: decoded,
      ),
    );
  }
  return mapDioException(e);
}

/// Why a refresh did (not) produce a session.
enum RefreshStatus { refreshed, noCredentials, rejected, unavailable }

class RefreshOutcome {
  const RefreshOutcome.refreshed() : status = RefreshStatus.refreshed, error = null;
  const RefreshOutcome.noCredentials() : status = RefreshStatus.noCredentials, error = null;
  const RefreshOutcome.rejected(ApiException this.error) : status = RefreshStatus.rejected;

  /// Offline, timeout, 5xx…: the stored credentials are kept.
  const RefreshOutcome.unavailable(ApiException this.error) : status = RefreshStatus.unavailable;

  final RefreshStatus status;
  final ApiException? error;
  bool get ok => status == RefreshStatus.refreshed;
}

/// A file returned by `GET /sessions/{id}/export`.
class ExportedFile {
  const ExportedFile({required this.bytes, required this.filename, required this.mimeType});
  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

enum ExportFormat {
  txt('text/plain'),
  md('text/markdown'),
  json('application/json');

  const ExportFormat(this.mimeType);
  final String mimeType;
  String get wire => name;
}

/// `attachment; filename="plate-417.md"` (also RFC 5987 `filename*=UTF-8''…`).
String? filenameFromDisposition(String? header) {
  if (header == null) return null;
  final star = RegExp(r"filename\*\s*=\s*([^']*)'[^']*'([^;]+)", caseSensitive: false).firstMatch(header);
  if (star != null) {
    try {
      return Uri.decodeComponent(star.group(2)!.trim());
    } on ArgumentError {
      // fall through to the plain parameter
    }
  }
  final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?', caseSensitive: false).firstMatch(header);
  final name = plain?.group(1)?.trim();
  if (name == null || name.isEmpty) return null;
  // Never trust a path from a header.
  return name.split(RegExp(r'[\\/]')).last;
}

/// Typed client for API contract v1 (mobile transport: Bearer tokens).
///
/// * Every request carries `X-AVA-Client: mobile`.
/// * On a `401` the client refreshes **once** (single-flight across concurrent
///   requests) and retries the original request **once**. If refresh fails the
///   stored refresh token is cleared and [sessionExpired] fires.
class ApiClient {
  ApiClient({required this.config, required this.tokens, Dio? dio, HttpClientAdapter? adapter})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: config.apiBase,
              connectTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 60),
              receiveTimeout: const Duration(seconds: 120),
              headers: {'X-AVA-Client': 'mobile', 'Accept': 'application/json'},
            ),
          ) {
    if (adapter != null) this.dio.httpClientAdapter = adapter;
    this.dio.interceptors.add(_AuthInterceptor(this));
  }

  final AppConfig config;
  final TokenStore tokens;
  final Dio dio;

  String? _accessToken;
  Future<RefreshOutcome>? _refreshInFlight;
  final StreamController<void> _expired = StreamController<void>.broadcast();

  /// Fires when the refresh token is rejected; the app must sign out.
  Stream<void> get sessionExpired => _expired.stream;

  String? get accessToken => _accessToken;
  bool get hasAccessToken => _accessToken != null;

  Future<void> adopt(AuthResponse auth) async {
    _accessToken = auth.accessToken;
    final refresh = auth.refreshToken;
    if (refresh != null) await tokens.writeRefreshToken(refresh);
  }

  Future<void> forget() async {
    _accessToken = null;
    await tokens.clear();
  }

  /// Exchanges the stored refresh token for a new pair. Returns `false` when
  /// there is no token, the server rejects it, or it cannot be reached.
  Future<bool> refresh() async => (await refreshOutcome()).ok;

  /// Like [refresh], but says *why* it failed, so start-up can tell "signed
  /// out" from "offline" (R04). Single-flight across concurrent callers.
  Future<RefreshOutcome> refreshOutcome() {
    return _refreshInFlight ??= _doRefresh().whenComplete(() => _refreshInFlight = null);
  }

  Future<RefreshOutcome> _doRefresh() async {
    final stored = await tokens.readRefreshToken();
    if (stored == null) return const RefreshOutcome.noCredentials();
    try {
      final res = await dio.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': stored},
        options: Options(extra: {_kNoAuth: true}),
      );
      // Signed out (or switched account) while this was in flight: the new
      // tokens belong to an ended session and must not replace what is stored.
      if (await tokens.readRefreshToken() != stored) return const RefreshOutcome.noCredentials();
      await adopt(AuthResponse.fromJson(asJson(res.data)));
      return const RefreshOutcome.refreshed();
    } on DioException catch (e) {
      final mapped = mapDioException(e);
      if (await tokens.readRefreshToken() != stored) return const RefreshOutcome.noCredentials();
      // Only a definitive rejection revokes the session; offline keeps it.
      if (mapped.code == ApiErrorCode.unauthorized || mapped.code == ApiErrorCode.forbidden) {
        await forget();
        _expired.add(null);
        return RefreshOutcome.rejected(mapped);
      }
      return RefreshOutcome.unavailable(mapped);
    } on FormatException catch (e) {
      return RefreshOutcome.unavailable(ApiException(code: ApiErrorCode.unknown, message: e.message));
    }
  }

  // ---- low-level -----------------------------------------------------------

  Future<Json> _json(Future<Response<dynamic>> request) async {
    try {
      final res = await request;
      return asJson(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<void> _empty(Future<Response<dynamic>> request) async {
    try {
      await request;
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Options _public() => Options(extra: {_kNoAuth: true});

  // ---- auth ------------------------------------------------------------------

  Future<AuthResponse> register(RegisterRequest req) async =>
      AuthResponse.fromJson(await _json(dio.post('/auth/register', data: req.toJson(), options: _public())));

  Future<AuthResponse> login(LoginRequest req) async =>
      AuthResponse.fromJson(await _json(dio.post('/auth/login', data: req.toJson(), options: _public())));

  /// Signs out on this device, then revokes the session on the server.
  ///
  /// The local tokens go **first**: clearing them after a slow revocation
  /// could wipe the credentials of whoever signed in meanwhile. Throws if the
  /// server could not confirm; the device is signed out either way.
  Future<void> logout() async {
    final stored = await tokens.readRefreshToken();
    await forget();
    if (stored == null) return;
    await _empty(dio.post('/auth/logout', data: {'refresh_token': stored}, options: _public()));
  }

  Future<User> me() async => User.fromJson(await _json(dio.get('/me')));

  Future<User> updateMe({String? displayName, AvaLanguage? locale}) async => User.fromJson(
    await _json(dio.patch('/me', data: {'display_name': ?displayName, if (locale != null) 'locale': locale.wire})),
  );

  Future<void> deleteMe() => _empty(dio.delete('/me'));

  // ---- account recovery (v1.2) ---------------------------------------------

  /// `POST /auth/password-reset/request` → `202`. The response is identical
  /// whether or not the account exists. `503` when mail is disabled.
  Future<RecoveryAccepted> requestPasswordReset(String email) async => RecoveryAccepted.fromJson(
    await _json(dio.post('/auth/password-reset/request', data: {'email': email.trim()}, options: _public())),
  );

  /// `POST /auth/password-reset/confirm` → `204` (signs out every device).
  Future<void> confirmPasswordReset({required String token, required String password}) => _empty(
    dio.post('/auth/password-reset/confirm', data: {'token': token.trim(), 'password': password}, options: _public()),
  );

  /// `POST /auth/email/verify/request` (signed in) → `202`.
  Future<RecoveryAccepted> requestEmailVerification() async =>
      RecoveryAccepted.fromJson(await _json(dio.post('/auth/email/verify/request')));

  /// `POST /auth/email/verify/confirm` → `204`.
  Future<void> confirmEmailVerification(String token) =>
      _empty(dio.post('/auth/email/verify/confirm', data: {'token': token.trim()}, options: _public()));

  // ---- system ----------------------------------------------------------------

  Future<Capabilities> capabilities() async =>
      Capabilities.fromJson(await _json(dio.get('/capabilities', options: _public())));

  // ---- sessions --------------------------------------------------------------

  Future<SessionDetail> createSession({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? title,
    AvaLanguage? language,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    FormData build() => FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename, contentType: DioMediaType.parse(mimeType)),
      'title': ?title,
      if (language != null) 'language': language.wire,
    });
    return SessionDetail.fromJson(
      await _json(
        dio.post(
          '/sessions',
          data: build(),
          // FormData is single-use; the refresh-retry path rebuilds it.
          options: Options(extra: {_kBodyFactory: build}),
          onSendProgress: onProgress,
          cancelToken: cancelToken,
        ),
      ),
    );
  }

  Future<CursorPage<SessionSummary>> listSessions({String? q, bool? pinned, int limit = 20, String? cursor}) async {
    final json = await _json(
      dio.get(
        '/sessions',
        queryParameters: {
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (pinned == true) 'pinned': true,
          'limit': limit,
          'cursor': ?cursor,
        },
      ),
    );
    return CursorPage.fromJson(json, SessionSummary.fromJson);
  }

  Future<SessionDetail> getSession(String id) async => SessionDetail.fromJson(await _json(dio.get('/sessions/$id')));

  Future<SessionSummary> updateSession(String id, {String? title, bool? pinned, List<String>? tags}) async =>
      SessionSummary.fromJson(
        await _json(dio.patch('/sessions/$id', data: {'title': ?title, 'pinned': ?pinned, 'tags': ?tags})),
      );

  Future<void> deleteSession(String id) => _empty(dio.delete('/sessions/$id'));

  /// `GET /sessions/{id}/image?variant=preview|thumb|original`.
  Future<Uint8List> sessionImage(String id, {String variant = 'preview'}) =>
      _bytes('/sessions/$id/image', {'variant': variant});

  /// v1.2: `GET /sessions/{id}/pages/{n}/image?variant=preview|thumb` (1-based).
  Future<Uint8List> pageImage(String id, int page, {String variant = 'preview'}) =>
      _bytes('/sessions/$id/pages/$page/image', {'variant': variant});

  Future<Uint8List> _bytes(String path, Map<String, Object?> query) async {
    try {
      final res = await dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// The server answers only when the model is done; a local one can take minutes.
  static final Options _aiCall = Options(receiveTimeout: const Duration(minutes: 11));

  Future<Analysis> createAnalysis(String sessionId, AnalysisKind kind, {AvaLanguage? language}) async =>
      Analysis.fromJson(
        await _json(
          dio.post(
            '/sessions/$sessionId/analyses',
            data: {'kind': kind.wire, if (language != null) 'language': language.wire},
            options: _aiCall,
          ),
        ),
      );

  Future<MessageExchange> createMessage(String sessionId, String content, {AvaLanguage? language}) async =>
      MessageExchange.fromJson(
        await _json(
          dio.post(
            '/sessions/$sessionId/messages',
            data: {'content': content, if (language != null) 'language': language.wire},
            options: _aiCall,
          ),
        ),
      );

  /// `GET /sessions/{id}/export?format=txt|md|json[&analysis_id=]`.
  Future<ExportedFile> exportSession(String id, ExportFormat format, {String? analysisId}) async {
    try {
      final res = await dio.get<List<int>>(
        '/sessions/$id/export',
        queryParameters: {'format': format.wire, 'analysis_id': ?analysisId},
        options: Options(responseType: ResponseType.bytes, headers: {'Accept': '*/*'}),
      );
      final type = res.headers.value('content-type')?.split(';').first.trim();
      return ExportedFile(
        bytes: Uint8List.fromList(res.data ?? const []),
        filename: filenameFromDisposition(res.headers.value('content-disposition')) ?? 'session-$id.${format.wire}',
        mimeType: (type == null || type.isEmpty) ? format.mimeType : type,
      );
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  // ---- agent (v1.1) ------------------------------------------------------------

  /// How long a running stream may stay silent. The server sends a
  /// keep-alive comment every 15 s, so this is four missed beats.
  static const Duration agentStallTimeout = Duration(seconds: 60);

  /// `POST /sessions/{id}/agent/runs` → typed SSE events.
  ///
  /// * Refreshes the access token once on a `401` *before* any byte is
  ///   streamed (the auth interceptor retries the request).
  /// * Error envelopes (`503 provider_unavailable`, `404`, `422`, `429`) map to
  ///   [ApiException] like every other call.
  /// * A stream that breaks or ends before `final`/`error` throws
  ///   [ApiErrorCode.connectionLost].
  /// * Cancelling [cancelToken] closes the connection (the server records
  ///   the run as cancelled) and ends the stream quietly.
  Stream<AgentEvent> runAgent(String sessionId, CreateAgentRunRequest request, {CancelToken? cancelToken}) async* {
    // An inner token owned by this stream: cancelling it releases the
    // connection and dio's stall timer as soon as the stream is done with
    // (terminal event, error, or the listener going away).
    final token = CancelToken();
    final outer = cancelToken;
    if (outer != null) {
      if (outer.isCancelled) return;
      unawaited(outer.whenCancel.then((_) => token.cancel('cancelled')));
    }
    bool cancelled() => (outer?.isCancelled ?? false) || token.isCancelled;
    final stall = StallGuard(agentStallTimeout, () => const _StreamStalled());
    try {
      final Response<ResponseBody> res;
      try {
        res = await dio.post<ResponseBody>(
          '/sessions/$sessionId/agent/runs',
          data: request.toJson(),
          cancelToken: token,
          options: Options(
            responseType: ResponseType.stream,
            // Stall detection is done below on the raw bytes (keep-alive
            // comments count as life); dio's per-request timer is off.
            receiveTimeout: Duration.zero,
            headers: {'Accept': 'text/event-stream'},
          ),
        );
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) return;
        throw await mapStreamedDioException(e);
      }
      final body = res.data;
      if (body == null) throw _lost('empty response');
      var terminal = false;
      try {
        final bytes = stall.bind(body.stream);
        await for (final event in decodeAgentEvents(bytes)) {
          yield event;
          if (event.isTerminal) {
            terminal = true;
            break;
          }
        }
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel || cancelled()) return;
        throw _lost(e.message ?? e.type.name);
      } on Exception catch (e) {
        // SocketException / HttpException from the platform client.
        if (cancelled()) return;
        throw _lost(e.toString());
      }
      if (!terminal && !cancelled()) throw _lost('stream ended before a terminal event');
    } finally {
      stall.stop();
      if (!token.isCancelled) token.cancel('stream finished');
    }
  }

  static ApiException _lost(String detail) =>
      ApiException(code: ApiErrorCode.connectionLost, message: 'connection lost: $detail');

  /// `GET /sessions/{id}/agent/runs` (newest first, ≤20).
  Future<List<AgentRun>> listAgentRuns(String sessionId) async {
    try {
      final res = await dio.get<dynamic>('/sessions/$sessionId/agent/runs');
      return asList(res.data, (e) => AgentRun.fromJson(asJson(e)));
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// `GET /sessions/{id}/agent/runs/{run_id}`: the run plus its execution log.
  Future<AgentRunDetail> getAgentRun(String sessionId, String runId) async =>
      AgentRunDetail.fromJson(await _json(dio.get('/sessions/$sessionId/agent/runs/$runId')));

  void dispose() {
    _expired.close();
    dio.close(force: true);
  }
}

/// No byte (not even a keep-alive) within [ApiClient.agentStallTimeout].
class _StreamStalled implements Exception {
  const _StreamStalled();
  @override
  String toString() => 'stream stalled';
}

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor(this.client);
  final ApiClient client;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = client._accessToken;
    if (options.extra[_kNoAuth] != true && token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final eligible =
        err.response?.statusCode == 401 && options.extra[_kNoAuth] != true && options.extra[_kRetried] != true;
    if (!eligible) return handler.next(err);
    // A streamed 401 body is never read; release the connection.
    final unread = err.response?.data;
    if (unread is ResponseBody) unawaited(unread.stream.drain<void>().catchError((Object _) {}));

    final refreshed = await client.refresh();
    if (!refreshed) return handler.next(err);

    final factory = options.extra[_kBodyFactory];
    final retry = options.copyWith(
      data: factory is Object Function() ? factory() : options.data,
      headers: {...options.headers, 'Authorization': 'Bearer ${client._accessToken}'},
      extra: {...options.extra, _kRetried: true},
    );
    try {
      handler.resolve(await client.dio.fetch<dynamic>(retry));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
