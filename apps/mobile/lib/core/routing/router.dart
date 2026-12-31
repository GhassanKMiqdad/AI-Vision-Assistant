import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/auth/password_reset_screen.dart';
import '../../features/auth/restore_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/session/session_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/workspace/splash_screen.dart';
import '../../features/workspace/workspace_screen.dart';
import '../motion/motion.dart';
import 'app_shell.dart';
import 'transitions.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const auth = '/auth';
  static const passwordReset = '/auth/reset';
  static const restore = '/restore';
  static const workspace = '/';
  static const history = '/archive';
  static const settings = '/settings';
  static String session(String id, {bool fresh = false}) => '/plate/$id${fresh ? '?fresh=1' : ''}';
}

/// Where the current auth state allows the user to be (R04): private routes
/// are reachable only when signed in; an unresolved (offline) restore shows
/// only the restore screen, never cached private content.
String? authRedirect(AsyncValue<AuthState> auth, String location) {
  if (auth.isLoading && !auth.hasValue) return location == Routes.splash ? null : Routes.splash;
  final value = auth.value;
  if (value is RestoreUnavailable) return location == Routes.restore ? null : Routes.restore;
  if (value is! SignedIn) {
    return (location == Routes.auth || location == Routes.passwordReset) ? null : Routes.auth;
  }
  const public = {Routes.auth, Routes.passwordReset, Routes.splash, Routes.restore};
  if (public.contains(location)) return Routes.workspace;
  return null;
}

/// Bridges Riverpod auth state into GoRouter's refresh.
class _AuthListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthListenable();
  ref.listen(authControllerProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  Page<void> page(BuildContext context, GoRouterState state, Widget child) =>
      FocusPullPage<void>(key: state.pageKey, reduced: context.reduceMotion, child: child);

  final router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, pageBuilder: (c, s) => page(c, s, const SplashScreen())),
      GoRoute(path: Routes.restore, pageBuilder: (c, s) => page(c, s, const RestoreScreen())),
      GoRoute(
        path: Routes.auth,
        pageBuilder: (c, s) => page(c, s, const AuthScreen()),
        routes: [GoRoute(path: 'reset', pageBuilder: (c, s) => page(c, s, const PasswordResetScreen()))],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.workspace, pageBuilder: (c, s) => NoTransitionPage(key: s.pageKey, child: const WorkspaceScreen()))],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.history, pageBuilder: (c, s) => NoTransitionPage(key: s.pageKey, child: const HistoryScreen()))],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.settings, pageBuilder: (c, s) => NoTransitionPage(key: s.pageKey, child: const SettingsScreen()))],
          ),
        ],
      ),
      GoRoute(
        path: '/plate/:id',
        parentNavigatorKey: _rootKey,
        pageBuilder: (c, s) =>
            page(c, s, SessionScreen(sessionId: s.pathParameters['id']!, fresh: s.uri.queryParameters['fresh'] == '1')),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
