import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../models/models.dart';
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
      return const ApiException(code: ApiErrorCode.unknown, message: 'cancelled');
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
  final data = response.data;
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
  Future<bool>? _refreshInFlight;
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
  /// there is no token or the server rejects it.
  Future<bool> refresh() {
    return _refreshInFlight ??= _doRefresh().whenComplete(() => _refreshInFlight = null);
  }

  Future<bool> _doRefresh() async {
    final stored = await tokens.readRefreshToken();
    if (stored == null) return false;
    try {
      final res = await dio.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': stored},
        options: Options(extra: {_kNoAuth: true}),
      );
      await adopt(AuthResponse.fromJson(asJson(res.data)));
      return true;
    } on DioException catch (e) {
      final mapped = mapDioException(e);
      // Only a definitive rejection revokes the session; offline keeps it.
      if (mapped.code == ApiErrorCode.unauthorized || mapped.code == ApiErrorCode.forbidden) {
        await forget();
        _expired.add(null);
      }
      return false;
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

  Future<void> logout() async {
    final stored = await tokens.readRefreshToken();
    if (stored == null) return;
    await _empty(dio.post('/auth/logout', data: {'refresh_token': stored}, options: _public()));
  }

  Future<User> me() async => User.fromJson(await _json(dio.get('/me')));

  Future<User> updateMe({String? displayName, AvaLanguage? locale}) async => User.fromJson(
    await _json(dio.patch('/me', data: {'display_name': ?displayName, if (locale != null) 'locale': locale.wire})),
  );

  Future<void> deleteMe() => _empty(dio.delete('/me'));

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

  Future<Uint8List> sessionImage(String id, {String variant = 'preview'}) async {
    try {
      final res = await dio.get<List<int>>(
        '/sessions/$id/image',
        queryParameters: {'variant': variant},
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Analysis> createAnalysis(String sessionId, AnalysisKind kind, {AvaLanguage? language}) async =>
      Analysis.fromJson(
        await _json(
          dio.post(
            '/sessions/$sessionId/analyses',
            data: {'kind': kind.wire, if (language != null) 'language': language.wire},
          ),
        ),
      );

  Future<MessageExchange> createMessage(String sessionId, String content, {AvaLanguage? language}) async =>
      MessageExchange.fromJson(
        await _json(
          dio.post(
            '/sessions/$sessionId/messages',
            data: {'content': content, if (language != null) 'language': language.wire},
          ),
        ),
      );

  void dispose() {
    _expired.close();
    dio.close(force: true);
  }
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
