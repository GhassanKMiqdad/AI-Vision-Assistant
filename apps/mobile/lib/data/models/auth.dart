import 'json.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.locale,
    required this.createdAt,
  });

  factory User.fromJson(Json json) => User(
        id: json['id'] as String,
        email: json['email'] as String,
        displayName: json['display_name'] as String?,
        locale: AvaLanguage.parse(json['locale']),
        createdAt: asDate(json['created_at']),
      );

  final String id;
  final String email;
  final String? displayName;
  final AvaLanguage locale;
  final DateTime createdAt;

  Json toJson() => {
        'id': id,
        'email': email,
        'display_name': displayName,
        'locale': locale.wire,
        'created_at': dateToJson(createdAt),
      };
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
  const RegisterRequest({
    required this.email,
    required this.password,
    this.displayName,
    this.locale,
  });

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
