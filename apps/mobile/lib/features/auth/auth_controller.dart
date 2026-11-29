import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../settings/settings_controller.dart';

sealed class AuthState {
  const AuthState();
}

class SignedOut extends AuthState {
  const SignedOut({this.expired = false});

  /// True when we got here because the refresh token was rejected.
  final bool expired;
}

class SignedIn extends AuthState {
  const SignedIn(this.user);
  final User user;
}

/// Session lifecycle. `build()` restores from the stored refresh token.
class AuthController extends AsyncNotifier<AuthState> {
  StreamSubscription<void>? _expiry;

  @override
  Future<AuthState> build() async {
    final repo = ref.watch(authRepositoryProvider);
    unawaited(_expiry?.cancel());
    _expiry = repo.sessionExpired.listen((_) => state = const AsyncData(SignedOut(expired: true)));
    ref.onDispose(() => _expiry?.cancel());
    try {
      final user = await repo.restore();
      return user == null ? const SignedOut() : SignedIn(user);
    } on ApiException {
      return const SignedOut();
    }
  }

  /// Throws [ApiException] for the form to present; state stays SignedOut.
  Future<void> signIn(String email, String password) async {
    final user = await ref.read(authRepositoryProvider).signIn(email, password);
    state = AsyncData(SignedIn(user));
  }

  Future<void> signUp(String email, String password, {String? displayName}) async {
    final locale = ref.read(settingsProvider).language;
    final user = await ref.read(authRepositoryProvider).signUp(
          email,
          password,
          displayName: displayName,
          locale: locale,
        );
    state = AsyncData(SignedIn(user));
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(SignedOut());
  }

  Future<void> deleteAccount() async {
    await ref.read(authRepositoryProvider).deleteAccount();
    state = const AsyncData(SignedOut());
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);
