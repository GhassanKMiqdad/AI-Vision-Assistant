import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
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
          child: IrisView(state: state, size: 26),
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
                style: ava.text.displayM.copyWith(fontSize: (ava.text.displayM.fontSize ?? 34) * 0.62, height: 1.1),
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

/// Title slot for inner pages: mono running head.
class TopBarTitle extends StatelessWidget {
  const TopBarTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Row(
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Text(
              ava.text.microCase(text),
              overflow: TextOverflow.ellipsis,
              style: ava.text.micro.copyWith(color: ava.palette.textPrimary),
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: AvaSpace.s3), Flexible(child: trailing!)],
      ],
    );
  }
}
