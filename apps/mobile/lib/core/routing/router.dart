import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/session/session_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/workspace/splash_screen.dart';
import '../../features/workspace/workspace_screen.dart';
import '../motion/motion.dart';
import 'transitions.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const auth = '/auth';
  static const workspace = '/';
  static const history = '/archive';
  static const settings = '/settings';
  static String session(String id, {bool fresh = false}) => '/plate/$id${fresh ? '?fresh=1' : ''}';
}

/// Bridges Riverpod auth state into GoRouter's refresh.
class _AuthListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthListenable();
  ref.listen(authControllerProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  Page<void> page(BuildContext context, GoRouterState state, Widget child) =>
      FocusPullPage<void>(key: state.pageKey, reduced: context.reduceMotion, child: child);

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) return loc == Routes.splash ? null : Routes.splash;
      final signedIn = auth.value is SignedIn;
      if (!signedIn) return loc == Routes.auth ? null : Routes.auth;
      if (loc == Routes.auth || loc == Routes.splash) return Routes.workspace;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, pageBuilder: (c, s) => page(c, s, const SplashScreen())),
      GoRoute(path: Routes.auth, pageBuilder: (c, s) => page(c, s, const AuthScreen())),
      GoRoute(path: Routes.workspace, pageBuilder: (c, s) => page(c, s, const WorkspaceScreen())),
      GoRoute(path: Routes.history, pageBuilder: (c, s) => page(c, s, const HistoryScreen())),
      GoRoute(path: Routes.settings, pageBuilder: (c, s) => page(c, s, const SettingsScreen())),
      GoRoute(
        path: '/plate/:id',
        pageBuilder: (c, s) => page(
          c,
          s,
          SessionScreen(sessionId: s.pathParameters['id']!, fresh: s.uri.queryParameters['fresh'] == '1'),
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
