import 'auth.dart' show EmailDelivery;
import 'json.dart';

/// Honesty contract: `live | basic | demo | unavailable`.
enum ProviderMode {
  live,
  basic,
  demo,
  unavailable;

  static ProviderMode parse(Object? v) => switch (v) {
    'live' => ProviderMode.live,
    'basic' => ProviderMode.basic,
    'demo' => ProviderMode.demo,
    _ => ProviderMode.unavailable,
  };

  String get wire => name;

  /// Results produced without a real model must carry a visible stamp.
  bool get needsStamp => this == ProviderMode.basic || this == ProviderMode.demo;
}

class ProviderStatus {
  const ProviderStatus({
    required this.provider,
    required this.model,
    required this.mode,
    required this.languages,
    required this.note,
    this.verified,
    this.checkedAt,
  });

  factory ProviderStatus.fromJson(Json json) => ProviderStatus(
    provider: (json['provider'] as String?) ?? 'none',
    model: json['model'] as String?,
    mode: ProviderMode.parse(json['mode']),
    languages: asList(json['languages'], AvaLanguage.parse),
    note: json['note'] as String?,
    verified: json['verified'] as bool?,
    checkedAt: asDateOrNull(json['checked_at']),
  );

  static const ProviderStatus none = ProviderStatus(
    provider: 'none',
    model: null,
    mode: ProviderMode.unavailable,
    languages: [],
    note: null,
  );

  final String provider;
  final String? model;
  final ProviderMode mode;
  final List<AvaLanguage> languages;
  final String? note;

  /// Remote providers: `null` = configured but not yet verified, `true` = the
  /// latest request/probe succeeded, `false` = it failed. [mode] is the
  /// *configured* mode; a `live` provider is only known to work when this is
  /// `true`.
  final bool? verified;
  final DateTime? checkedAt;

  /// What the UI may honestly claim about a configured provider.
  ProviderHealth get health {
    if (mode != ProviderMode.live) return ProviderHealth.notLive;
    return switch (verified) {
      true => ProviderHealth.verified,
      false => ProviderHealth.unreachable,
      null => ProviderHealth.unverified,
    };
  }

  Json toJson() => {
    'provider': provider,
    'model': model,
    'mode': mode.wire,
    'languages': languages.map((l) => l.wire).toList(),
    'note': note,
    'verified': verified,
    'checked_at': checkedAt == null ? null : dateToJson(checkedAt!),
  };
}

enum ProviderHealth {
  /// Not configured as live (basic / demo / unavailable): see [ProviderMode].
  notLive,

  /// Configured live; nothing has checked it yet.
  unverified,

  /// Configured live and the latest request or probe succeeded.
  verified,

  /// Configured live but the latest request or probe failed.
  unreachable,
}

class UploadLimits {
  const UploadLimits({
    required this.maxUploadBytes,
    required this.acceptedMimeTypes,
    required this.maxPdfPages,
    required this.maxQuestionChars,
  });

  factory UploadLimits.fromJson(Json json) => UploadLimits(
    maxUploadBytes: asInt(json['max_upload_bytes']),
    acceptedMimeTypes: asList(json['accepted_mime_types'], (e) => e as String),
    maxPdfPages: asInt(json['max_pdf_pages']),
    maxQuestionChars: asInt(json['max_question_chars']),
  );

  /// Contract defaults (section 5), used until `/capabilities` answers.
  static const UploadLimits defaults = UploadLimits(
    maxUploadBytes: 15 * 1024 * 1024,
    acceptedMimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'application/pdf'],
    maxPdfPages: 10,
    maxQuestionChars: 2000,
  );

  final int maxUploadBytes;
  final List<String> acceptedMimeTypes;
  final int maxPdfPages;
  final int maxQuestionChars;

  Json toJson() => {
    'max_upload_bytes': maxUploadBytes,
    'accepted_mime_types': acceptedMimeTypes,
    'max_pdf_pages': maxPdfPages,
    'max_question_chars': maxQuestionChars,
  };
}

class Capabilities {
  const Capabilities({
    required this.vision,
    required this.ocr,
    required this.detection,
    required this.limits,
    this.agent = ProviderStatus.none,
    this.emailDelivery = EmailDelivery.disabled,
  });

  factory Capabilities.fromJson(Json json) => Capabilities(
    vision: ProviderStatus.fromJson(asJson(json['vision'])),
    ocr: ProviderStatus.fromJson(asJson(json['ocr'])),
    detection: json['detection'] == null ? ProviderStatus.none : ProviderStatus.fromJson(asJson(json['detection'])),
    limits: UploadLimits.fromJson(asJson(json['limits'])),
    // v1.1; older servers omit it, which means "no agent".
    agent: json['agent'] == null ? ProviderStatus.none : ProviderStatus.fromJson(asJson(json['agent'])),
    // v1.2; older servers omit `account`, which means no recovery mail.
    emailDelivery: json['account'] is Map ? EmailDelivery.parse(asJson(json['account'])['email_delivery']) : EmailDelivery.disabled,
  );

  final ProviderStatus vision;
  final ProviderStatus ocr;
  final ProviderStatus detection;
  final UploadLimits limits;

  /// Tool-using agent model; `unavailable` until a local model is configured.
  final ProviderStatus agent;

  /// `account.email_delivery`: `disabled | outbox` (development, not delivered) `| smtp`.
  final EmailDelivery emailDelivery;

  bool get agentAvailable => agent.mode == ProviderMode.live || agent.mode == ProviderMode.demo;

  Json toJson() => {
    'vision': vision.toJson(),
    'ocr': ocr.toJson(),
    'detection': detection.toJson(),
    'agent': agent.toJson(),
    'account': {'email_delivery': emailDelivery.wire},
    'limits': limits.toJson(),
  };
}
