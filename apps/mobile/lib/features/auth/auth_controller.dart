import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../session/speech_service.dart';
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

/// Start-up could not reach the server to check the stored session (R04).
///
/// The credentials are **kept** (the user can retry without typing a
/// password), and no private content is shown until the session is checked.
class RestoreUnavailable extends AuthState {
  const RestoreUnavailable(this.error, {this.retrying = false});
  final ApiException error;
  final bool retrying;
}

/// Session lifecycle. `build()` restores from the stored refresh token.
///
/// Every transition that changes *who* is signed in (sign-out, expiry,
/// deletion, account switch) also stops speech and drops decoded images, and
/// — through [currentIdentityProvider] — rebuilds every identity-scoped
/// provider (workspace drafts, image cache, history, sessions) (R01).
class AuthController extends AsyncNotifier<AuthState> {
  StreamSubscription<void>? _expiry;

  @override
  Future<AuthState> build() async {
    final repo = ref.watch(authRepositoryProvider);
    unawaited(_expiry?.cancel());
    _expiry = repo.sessionExpired.listen((_) => _set(const SignedOut(expired: true)));
    ref.onDispose(() => _expiry?.cancel());
    return _restore();
  }

  Future<AuthState> _restore() async {
    final result = await ref.read(authRepositoryProvider).restore();
    return switch (result.status) {
      RestoreStatus.restored => SignedIn(result.user!),
      RestoreStatus.noCredentials => const SignedOut(),
      RestoreStatus.rejected => const SignedOut(expired: true),
      RestoreStatus.unavailable => RestoreUnavailable(result.error!),
    };
  }

  /// Retries an offline restore with the stored credentials (no password).
  Future<void> retryRestore() async {
    final current = state.value;
    if (current is! RestoreUnavailable || current.retrying) return;
    state = AsyncData(RestoreUnavailable(current.error, retrying: true));
    _set(await _restore());
  }

  /// Gives up on the stored session on this device (offline): forgets the
  /// local credentials and shows sign-in.
  Future<void> forgetStoredSession() async {
    await ref.read(authRepositoryProvider).forgetLocally();
    _set(const SignedOut());
  }

  /// Throws [ApiException] for the form to present; state stays SignedOut.
  Future<void> signIn(String email, String password) async {
    final user = await ref.read(authRepositoryProvider).signIn(email, password);
    _set(SignedIn(user));
  }

  Future<void> signUp(String email, String password, {String? displayName}) async {
    final locale = ref.read(settingsProvider).language;
    final user = await ref
        .read(authRepositoryProvider)
        .signUp(email, password, displayName: displayName, locale: locale);
    _set(SignedIn(user));
  }

  Future<void> signOut() async {
    // Drop private state first, so nothing of this account stays on screen
    // while revocation is in flight.
    _set(const SignedOut());
    await ref.read(authRepositoryProvider).signOut();
  }

  Future<void> deleteAccount() async {
    await ref.read(authRepositoryProvider).deleteAccount();
    _set(const SignedOut());
  }

  /// Re-reads `/me` (e.g. after e-mail verification). Failures keep the
  /// current user.
  Future<void> refreshUser() async {
    final current = state.value;
    if (current is! SignedIn) return;
    try {
      final user = await ref.read(authRepositoryProvider).me();
      if (state.value is SignedIn && (state.value! as SignedIn).user.id == user.id) _set(SignedIn(user));
    } on ApiException {
      // Keep what we have.
    }
  }

  void _set(AuthState next) {
    final before = _identityOf(state.value);
    final after = _identityOf(next);
    if (before != after) _releasePrivateState();
    state = AsyncData(next);
  }

  void _releasePrivateState() {
    try {
      unawaited(ref.read(speechServiceProvider).stop());
    } on Object {
      // No speech engine (tests, unsupported platform): nothing to stop.
    }
    ref.read(decodedImageReleaseProvider)();
  }
}

String? _identityOf(AuthState? s) => s is SignedIn ? s.user.id : null;

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);

/// The signed-in user's id, or `null`. Private, per-account state (drafts,
/// image cache, history, sessions, agent runs) watches this and is rebuilt —
/// dropped — whenever it changes (R01).
final currentIdentityProvider = Provider<String?>((ref) {
  return ref.watch(authControllerProvider.select((a) => _identityOf(a.value)));
});
