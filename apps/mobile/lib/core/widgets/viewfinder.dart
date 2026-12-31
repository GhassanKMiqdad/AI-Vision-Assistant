import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';

/// Viewfinder framing: corner brackets + crop marks around the stage.
/// "The machine is looking at this." Never a rounded card.
class Viewfinder extends StatelessWidget {
  const Viewfinder({
    super.key,
    required this.child,
    this.inset = AvaSpace.s4,
    this.bracket = 18,
    this.color,
    this.active = false,
    this.cropMarks = true,
  });

  final Widget child;

  /// Distance from the outer edge to the framed content.
  final double inset;
  final double bracket;
  final Color? color;

  /// Active frames (something is being looked at) draw brighter brackets.
  final bool active;
  final bool cropMarks;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return CustomPaint(
      foregroundPainter: _ViewfinderPainter(
        color: color ?? (active ? p.textPrimary : p.lineStrong),
        tick: p.lineStrong,
        inset: inset,
        bracket: bracket,
        cropMarks: cropMarks,
      ),
      child: Padding(padding: EdgeInsetsDirectional.all(inset), child: child),
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  _ViewfinderPainter({
    required this.color,
    required this.tick,
    required this.inset,
    required this.bracket,
    required this.cropMarks,
  });

  final Color color;
  final Color tick;
  final double inset;
  final double bracket;
  final bool cropMarks;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;
    final o = inset / 2;
    final r = Rect.fromLTRB(o, o, size.width - o, size.height - o);
    final b = bracket.clamp(6.0, r.shortestSide / 3);

    void corner(Offset at, double dx, double dy) {
      canvas.drawLine(at, at + Offset(dx * b, 0), paint);
      canvas.drawLine(at, at + Offset(0, dy * b), paint);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomLeft, 1, -1);
    corner(r.bottomRight, -1, -1);

    if (cropMarks) {
      final t = Paint()
        ..color = tick
        ..strokeWidth = 1;
      const len = 6.0;
      final cx = size.width / 2;
      final cy = size.height / 2;
      canvas.drawLine(Offset(cx, r.top - len / 2), Offset(cx, r.top + len / 2), t);
      canvas.drawLine(Offset(cx, r.bottom - len / 2), Offset(cx, r.bottom + len / 2), t);
      canvas.drawLine(Offset(r.left - len / 2, cy), Offset(r.left + len / 2, cy), t);
      canvas.drawLine(Offset(r.right - len / 2, cy), Offset(r.right + len / 2, cy), t);
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter old) =>
      old.color != color || old.inset != inset || old.bracket != bracket || old.cropMarks != cropMarks;
}

/// The stage surface: sunken neutral with the single permitted 1-step tonal
/// vignette.
class StageSurface extends StatelessWidget {
  const StageSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(radius: 0.9, colors: [p.surface, p.sunken], stops: const [0.55, 1]),
      ),
      child: child,
    );
  }
}

/// Monospace meta strip: `4032×3024 · 2.1 MB · JPEG · LANDSCAPE`.
/// Technical values stay Western-digit mono in both locales.
class MetaStrip extends StatelessWidget {
  const MetaStrip({super.key, required this.items, this.trailing, this.color, this.semanticLabel});

  final List<String> items;
  final String? trailing;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final style = ava.text.data.copyWith(color: color ?? ava.palette.textSecondary);
    final sep = Text('  ·  ', style: style.copyWith(color: ava.palette.textTertiary));
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) children.add(sep);
      children.add(Text(items[i], textDirection: dataDirection(items[i]), style: style));
    }
    return Semantics(
      label: semanticLabel ?? [...items, ?trailing].join(', '),
      child: ExcludeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: children),
            ),
            if (trailing != null) Text(trailing!, textDirection: TextDirection.ltr, style: style),
          ],
        ),
      ),
    );
  }
}
