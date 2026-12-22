import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../widgets/glyphs.dart';
import '../widgets/scaffold.dart';

/// The three top-level destinations behind a labelled bottom navigation.
/// Each keeps its own state (scroll, search) while another is shown.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: AvaTheme.of(context).palette.canvas,
      body: shell,
      bottomNavigationBar: AvaBottomNav(
        index: shell.currentIndex,
        // Re-selecting the current tab returns it to its first page.
        onSelect: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          AvaDestination(glyph: AvaGlyphKind.home, label: l.navHome, key: const ValueKey('nav-home')),
          AvaDestination(glyph: AvaGlyphKind.archive, label: l.navArchive, key: const ValueKey('nav-history')),
          AvaDestination(glyph: AvaGlyphKind.settings, label: l.navSettings, key: const ValueKey('nav-settings')),
        ],
      ),
    );
  }
}
