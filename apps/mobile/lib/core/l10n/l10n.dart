import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import '../../data/models/models.dart';
import 'gen/app_localizations.dart';

export 'gen/app_localizations.dart';

/// Delegates for the decoupled `material_ui` / `cupertino_ui` libraries
/// (the generated list still points at the deprecated `flutter/material`).
const List<LocalizationsDelegate<Object>> avaLocalizationsDelegates = [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
];

const List<Locale> avaSupportedLocales = [Locale('ar'), Locale('en')];

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]');

/// Wraps a technical value (sizes, dimensions, MIME tokens) in a Unicode
/// left-to-right isolate so it never reorders inside Arabic prose.
String ltr(String s) => '\u2066$s\u2069';

/// Technical data is always laid out LTR unless it actually contains Arabic.
TextDirection dataDirection(String s) => _arabicScript.hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

String formatBytes(int bytes) {
  final String raw;
  if (bytes < 1024) {
    raw = '$bytes B';
  } else if (bytes < 1024 * 1024) {
    raw = '${(bytes / 1024).toStringAsFixed(0)} KB';
  } else {
    final mb = bytes / (1024 * 1024);
    raw = '${mb.toStringAsFixed(mb >= 10 || mb == mb.roundToDouble() ? 0 : 1)} MB';
  }
  return ltr(raw);
}

/// MIME → short mono token (`JPEG`, `PNG`, `PDF`).
String mimeToken(String mime) {
  final sub = mime.split('/').last.toUpperCase();
  return switch (sub) {
    'JPG' || 'PJPEG' => 'JPEG',
    _ => sub,
  };
}

/// Plain-language message for an API failure. [origin] is the API server shown
/// in network errors so people can tell a dead server from a dead network.
String describeApiError(
  AppLocalizations l,
  ApiException e, {
  required String origin,
  bool credentials = false,
  UploadLimits? limits,
}) {
  switch (e.code) {
    case ApiErrorCode.network:
      return l.errNetwork(origin);
    case ApiErrorCode.timeout:
      return l.errTimeout;
    case ApiErrorCode.connectionLost:
      return l.errConnectionLost;
    case ApiErrorCode.unauthorized:
      return credentials ? l.errBadCredentials : l.errSessionExpired;
    case ApiErrorCode.conflict:
      return l.errConflict;
    case ApiErrorCode.rateLimited:
      final s = e.retryAfter?.inSeconds;
      return s == null ? l.errRateLimited : l.errRateLimitedSeconds(s);
    case ApiErrorCode.fileTooLarge:
      return l.errFileTooLarge(formatBytes((limits ?? UploadLimits.defaults).maxUploadBytes));
    case ApiErrorCode.unsupportedMediaType:
      return l.errUnsupportedType((limits ?? UploadLimits.defaults).acceptedMimeTypes.map(mimeToken).join(', '));
    case ApiErrorCode.invalidImage:
      // PDF rendering budgets (422 invalid_image, `details.limit`).
      final d = e.details;
      final limit = d is Map ? d['limit'] : null;
      return switch (limit) {
        'total_pixels' => l.errPdfPixels,
        'output_bytes' => l.errPdfBytes,
        'processing_seconds' => l.errPdfTime,
        _ => l.errInvalidImage,
      };
    case ApiErrorCode.incompleteMedia:
      return l.errIncompleteMedia;
    case ApiErrorCode.providerUnavailable:
      return l.errProviderUnavailable;
    case ApiErrorCode.providerError:
      return l.errProviderError;
    case ApiErrorCode.providerTimeout:
      return l.errProviderTimeout;
    case ApiErrorCode.notFound:
      return l.errNotFound;
    case ApiErrorCode.validationError:
    case ApiErrorCode.badRequest:
      return e.message.isNotEmpty && !e.message.startsWith('HTTP') ? e.message : l.errValidation;
    case ApiErrorCode.forbidden:
    case ApiErrorCode.cancelled:
    case ApiErrorCode.internalError:
    case ApiErrorCode.unknown:
      return l.errGeneric;
  }
}

/// Error messages stored on failed analyses/messages come from the API and
/// are already human-readable; fall back to the code mapping otherwise.
String describeErrorBody(AppLocalizations l, ErrorBody? body, {required String origin}) {
  if (body == null) return l.errGeneric;
  if (body.message.trim().isNotEmpty) return body.message;
  return describeApiError(
    l,
    ApiException(code: body.code, message: body.message, requestId: body.requestId, details: body.details),
    origin: origin,
  );
}
