import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/ava_typography.dart';
import '../theme/tokens.g.dart';
import 'glyphs.dart';
import 'iris_view.dart';
import 'primitives.dart';

/// Page frame: canvas background, safe area, our top bar, optional bottom.
class AvaScaffold extends StatelessWidget {
  const AvaScaffold({super.key, required this.topBar, required this.body, this.bottom, this.banner});

  final Widget topBar;
  final Widget? banner;
  final Widget body;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return Scaffold(
      backgroundColor: p.canvas,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: bottom == null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topBar,
            ?banner,
            Expanded(child: body),
            if (bottom != null) SafeArea(top: false, child: bottom!),
          ],
        ),
      ),
    );
  }
}

/// Small header mark: the iris receded to 26dp, plus the wordmark.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.state = IrisState.idle, this.showWordmark = true});
  final IrisState state;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final l = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Hero(
          tag: 'ava-iris-mark',
          child: IrisView(state: state, size: 30),
        ),
        if (showWordmark) ...[
          const SizedBox(width: AvaSpace.s3),
          // A brand name scales down to fit; it is never truncated.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l.appName,
                maxLines: 1,
                style: ava.text.displayM.copyWith(fontSize: (ava.text.displayM.fontSize ?? 34) * 0.66, height: 1.1),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class BackGlyphButton extends StatelessWidget {
  const BackGlyphButton({super.key, this.fallback = '/'});
  final String fallback;

  @override
  Widget build(BuildContext context) {
    return GlyphButton(
      glyph: AvaGlyphKind.back,
      label: context.l10n.navBack,
      onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
    );
  }
}

/// Title slot for inner pages: a readable one-line title.
class TopBarTitle extends StatelessWidget {
  const TopBarTitle(this.text, {super.key, this.trailing, this.subtitle});
  final String text;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Row(
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ava.text.body.weight(600).copyWith(color: ava.palette.textPrimary),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    // Wrap instead of cutting at large text sizes.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ava.text.data.copyWith(color: ava.palette.textSecondary),
                  ),
              ],
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: AvaSpace.s3), Flexible(child: trailing!)],
      ],
    );
  }
}

/// One bottom-navigation destination.
class AvaDestination {
  const AvaDestination({required this.glyph, required this.label, this.key});
  final AvaGlyphKind glyph;
  final String label;
  final Key? key;
}

/// Labelled bottom navigation (Home · History · Settings). Every destination
/// shows its label; the selected one gets an Ion indicator *and* a heavier
/// label (never colour alone). 64dp tall plus the bottom safe area.
class AvaBottomNav extends StatelessWidget {
  const AvaBottomNav({super.key, required this.index, required this.onSelect, required this.destinations});
  final int index;
  final ValueChanged<int> onSelect;
  final List<AvaDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: context.l10n.navMain,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AvaLayout.bottomNavHeight),
            // Equal-height targets at the row's own height: a bare stretching
            // Row would take the whole screen in the scaffold's bottom slot.
            child: IntrinsicHeight(
              child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, d) in destinations.indexed)
                  Expanded(
                    child: AvaPressable(
                      key: d.key,
                      onTap: () => onSelect(i),
                      semanticLabel: d.label,
                      selected: i == index,
                      excludeChildSemantics: true,
                      radius: AvaRadius.control,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2, horizontal: AvaSpace.s1),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedContainer(
                              duration: context.motion(AvaDurations.quick),
                              width: 56,
                              height: 30,
                              decoration: BoxDecoration(
                                color: i == index ? p.ionSubtle : null,
                                borderRadius: BorderRadius.circular(AvaRadius.round),
                              ),
                              alignment: Alignment.center,
                              child: AvaGlyph(d.glyph, size: 22, color: i == index ? p.ion : p.textSecondary),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              d.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: ava.text.data
                                  .copyWith(
                                    fontFamily: ava.text.label.fontFamily,
                                    fontFamilyFallback: ava.text.label.fontFamilyFallback,
                                    fontSize: 13,
                                    letterSpacing: 0,
                                    color: i == index ? p.textPrimary : p.textSecondary,
                                  )
                                  .weight(i == index ? 600 : 500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
