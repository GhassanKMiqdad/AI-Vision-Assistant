import 'package:flutter/foundation.dart';

/// Build-time configuration. Nothing here is a secret.
///
/// `--dart-define=AVA_API_URL=https://api.example.org` overrides the base URL.
/// Defaults: Android emulator reaches the host via 10.0.2.2; everything else
/// (iOS simulator, web, desktop) uses localhost.
class AppConfig {
  const AppConfig({required this.apiOrigin});

  factory AppConfig.fromEnvironment() {
    const defined = String.fromEnvironment('AVA_API_URL');
    if (defined.isNotEmpty) return AppConfig(apiOrigin: _trim(defined));
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return AppConfig(apiOrigin: isAndroid ? 'http://10.0.2.2:8000' : 'http://localhost:8000');
  }

  /// Scheme + host + port, no trailing slash, no `/api/v1`.
  final String apiOrigin;

  String get apiBase => '$apiOrigin/api/v1';

  /// Resolves a contract-relative URL such as `/api/v1/sessions/{id}/image`.
  String resolve(String relative) =>
      relative.startsWith('http') ? relative : '$apiOrigin${relative.startsWith('/') ? '' : '/'}$relative';

  static String _trim(String s) {
    var out = s.trim();
    while (out.endsWith('/')) {
      out = out.substring(0, out.length - 1);
    }
    if (out.endsWith('/api/v1')) out = out.substring(0, out.length - '/api/v1'.length);
    return out;
  }
}
