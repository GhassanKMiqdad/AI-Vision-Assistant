import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../features/auth/auth_controller.dart' show currentIdentityProvider;
import 'api/api_client.dart';
import 'api/token_store.dart';
import 'models/models.dart';
import 'repositories.dart';

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

/// Overridden in `main()` with the loaded instance (and in tests).
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(config: ref.watch(appConfigProvider), tokens: ref.watch(tokenStoreProvider));
  ref.onDispose(client.dispose);
  return client;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(apiClientProvider)));
/// Identity-scoped (R01/R08): a new repository — with an empty image cache
/// and its own change bus — per signed-in account; the old one is closed.
final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  ref.watch(currentIdentityProvider);
  final repo = SessionRepository(ref.watch(apiClientProvider));
  ref.onDispose(repo.dispose);
  return repo;
});

/// Drops decoded images from Flutter's in-memory image cache (sign-out,
/// account switch). A seam so tests can observe it.
final decodedImageReleaseProvider = Provider<void Function()>((ref) {
  return () {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.clearLiveImages();
  };
});
final agentRepositoryProvider = Provider<AgentRepository>((ref) => AgentRepository(ref.watch(apiClientProvider)));
final capabilitiesRepositoryProvider = Provider<CapabilitiesRepository>(
  (ref) => CapabilitiesRepository(ref.watch(apiClientProvider)),
);

/// `/capabilities`; `null` data means "unreachable, using contract defaults".
final capabilitiesProvider = FutureProvider<Capabilities?>((ref) async {
  try {
    return await ref.watch(capabilitiesRepositoryProvider).fetch();
  } on ApiException {
    return null;
  }
});

final uploadLimitsProvider = Provider<UploadLimits>((ref) {
  return ref.watch(capabilitiesProvider).value?.limits ?? UploadLimits.defaults;
});
