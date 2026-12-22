import 'json.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.locale,
    required this.createdAt,
    this.emailVerifiedAt,
  });

  factory User.fromJson(Json json) => User(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['display_name'] as String?,
    locale: AvaLanguage.parse(json['locale']),
    createdAt: asDate(json['created_at']),
    emailVerifiedAt: asDateOrNull(json['email_verified_at']),
  );

  final String id;
  final String email;
  final String? displayName;
  final AvaLanguage locale;
  final DateTime createdAt;

  /// v1.2: when the address was confirmed; `null` = not verified.
  final DateTime? emailVerifiedAt;

  bool get emailVerified => emailVerifiedAt != null;

  Json toJson() => {
    'id': id,
    'email': email,
    'display_name': displayName,
    'locale': locale.wire,
    'created_at': dateToJson(createdAt),
    'email_verified_at': emailVerifiedAt == null ? null : dateToJson(emailVerifiedAt!),
  };
}

/// Where account e-mail goes (`Capabilities.account.email_delivery`).
enum EmailDelivery {
  /// Mail is not configured: recovery flows are unavailable.
  disabled,

  /// Development only: messages are written to the server's local outbox and
  /// are **not delivered** to anyone's inbox.
  outbox,

  /// Real delivery over SMTP.
  smtp;

  static EmailDelivery parse(Object? v) => switch (v) {
    'outbox' => EmailDelivery.outbox,
    'smtp' => EmailDelivery.smtp,
    _ => EmailDelivery.disabled,
  };

  String get wire => name;
  bool get available => this != EmailDelivery.disabled;
}

/// `202 {status: "accepted", delivery: "outbox" | "smtp"}` from the recovery
/// request endpoints. Identical whether or not the account exists.
class RecoveryAccepted {
  const RecoveryAccepted({required this.delivery});
  factory RecoveryAccepted.fromJson(Json json) => RecoveryAccepted(delivery: EmailDelivery.parse(json['delivery']));
  final EmailDelivery delivery;
  Json toJson() => {'status': 'accepted', 'delivery': delivery.wire};
}

class AuthResponse {
  const AuthResponse({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresIn,
  });

  factory AuthResponse.fromJson(Json json) => AuthResponse(
    user: User.fromJson(asJson(json['user'])),
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String?,
    tokenType: (json['token_type'] as String?) ?? 'bearer',
    expiresIn: asInt(json['expires_in']),
  );

  final User user;
  final String accessToken;

  /// Always present for `X-AVA-Client: mobile`; `null` only for web clients.
  final String? refreshToken;
  final String tokenType;
  final int expiresIn;

  Json toJson() => {
    'user': user.toJson(),
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'token_type': tokenType,
    'expires_in': expiresIn,
  };
}

class RegisterRequest {
  const RegisterRequest({required this.email, required this.password, this.displayName, this.locale});

  final String email;
  final String password;
  final String? displayName;
  final AvaLanguage? locale;

  Json toJson() => {
    'email': email,
    'password': password,
    if (displayName != null && displayName!.isNotEmpty) 'display_name': displayName,
    if (locale != null) 'locale': locale!.wire,
  };
}

class LoginRequest {
  const LoginRequest({required this.email, required this.password});
  final String email;
  final String password;
  Json toJson() => {'email': email, 'password': password};
}

/// Password rules from the contract (Argon2id server side).
abstract final class PasswordRules {
  static const int min = 10;
  static const int max = 128;
}
