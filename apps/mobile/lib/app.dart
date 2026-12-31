import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n/l10n.dart';
import 'core/motion/motion.dart';
import 'core/routing/router.dart';
import 'core/theme/ava_theme.dart';
import 'features/settings/settings_controller.dart';

/// Resolves theme (Obsidian/Paper × contrast), locale (Arabic default) and
/// reduced motion, then hands off to the router.
class AvaApp extends ConsumerWidget {
  const AvaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    final arabic = settings.language.isRtl;
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final platformHighContrast = MediaQuery.highContrastOf(context);
    final dark = switch (settings.theme) {
      ThemePref.system => platformBrightness == Brightness.dark,
      ThemePref.obsidian => true,
      ThemePref.paper => false,
    };
    final ava = AvaTheme.resolve(
      dark: dark,
      highContrast: settings.highContrast || platformHighContrast,
      arabic: arabic,
    );
    final theme = buildThemeData(ava);

    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: theme,
      themeAnimationDuration: Duration.zero,
      locale: settings.locale,
      supportedLocales: avaSupportedLocales,
      localizationsDelegates: avaLocalizationsDelegates,
      builder: (context, child) => AvaShell(child: child ?? const SizedBox.shrink()),
    );
  }
}

/// Everything under the app shares the resolved motion preference and an
/// explicit canvas background (no default Material surface).
class AvaShell extends ConsumerWidget {
  const AvaShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final mq = MediaQuery.of(context);
    final reduced = settings.reduceMotion(platformDisablesAnimations: mq.disableAnimations);
    final ava = AvaTheme.of(context);
    return MotionScope(
      reduced: reduced,
      child: ColoredBox(
        color: ava.palette.canvas,
        child: DefaultTextStyle(style: ava.text.body, child: child),
      ),
    );
  }
}
