import 'json.dart';

/// Contract error codes (section 4) plus two client-only codes for transport
/// failures that never reached the API.
enum ApiErrorCode {
  badRequest('bad_request'),
  unauthorized('unauthorized'),
  forbidden('forbidden'),
  notFound('not_found'),
  conflict('conflict'),
  fileTooLarge('file_too_large'),
  unsupportedMediaType('unsupported_media_type'),
  validationError('validation_error'),
  invalidImage('invalid_image'),
  rateLimited('rate_limited'),
  providerError('provider_error'),
  providerUnavailable('provider_unavailable'),
  providerTimeout('provider_timeout'),
  internalError('internal_error'),

  /// v1.2 (500): stored pages of a document are missing (`details.missing_pages`).
  incompleteMedia('incomplete_media'),

  /// Client-side: the server could not be reached (DNS, refused, offline).
  network('network'),

  /// Client-side: the request timed out before a response arrived.
  timeout('timeout'),

  /// Client-side: a streamed response (agent run) was cut off before its
  /// terminal event: connectivity loss, a dropped socket or a stalled stream.
  connectionLost('connection_lost'),

  /// Client-side: the request was cancelled on purpose (sign-out, user cancel).
  cancelled('client_cancelled'),

  /// Anything we do not recognise. Kept so unknown codes never crash parsing.
  unknown('unknown');

  const ApiErrorCode(this.wire);
  final String wire;

  static ApiErrorCode parse(Object? v) =>
      ApiErrorCode.values.firstWhere((c) => c.wire == v, orElse: () => ApiErrorCode.unknown);

  /// Fallback when a non-2xx response carries no parsable error body.
  static ApiErrorCode fromStatus(int? status) => switch (status) {
    400 => ApiErrorCode.badRequest,
    401 => ApiErrorCode.unauthorized,
    403 => ApiErrorCode.forbidden,
    404 => ApiErrorCode.notFound,
    409 => ApiErrorCode.conflict,
    413 => ApiErrorCode.fileTooLarge,
    415 => ApiErrorCode.unsupportedMediaType,
    422 => ApiErrorCode.validationError,
    429 => ApiErrorCode.rateLimited,
    502 => ApiErrorCode.providerError,
    503 => ApiErrorCode.providerUnavailable,
    504 => ApiErrorCode.providerTimeout,
    500 => ApiErrorCode.internalError,
    _ => ApiErrorCode.unknown,
  };
}

/// `ErrorBody { code, message, details?, request_id }`.
class ErrorBody {
  const ErrorBody({required this.code, required this.message, this.details, this.requestId});

  factory ErrorBody.fromJson(Json json) => ErrorBody(
    code: ApiErrorCode.parse(json['code']),
    message: (json['message'] as String?) ?? '',
    details: json['details'],
    requestId: json['request_id'] as String?,
  );

  final ApiErrorCode code;
  final String message;

  /// `Record<string, unknown>` in the contract, but validation errors send a
  /// list of `{loc, msg}`; kept raw.
  final Object? details;
  final String? requestId;

  Json toJson() => {'code': code.wire, 'message': message, 'details': details, 'request_id': requestId};
}

/// The single exception type the data layer throws.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.requestId,
    this.retryAfter,
    this.details,
  });

  final ApiErrorCode code;

  /// Server-provided message (already localised by the API when possible).
  final String message;
  final int? statusCode;
  final String? requestId;
  final Duration? retryAfter;
  final Object? details;

  bool get isAuth => code == ApiErrorCode.unauthorized;

  @override
  String toString() => 'ApiException(${code.wire}, $statusCode, $message)';
}
