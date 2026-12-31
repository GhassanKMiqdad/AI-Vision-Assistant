import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Hairline glyph set drawn in code — no icon font, no stock icons.
///
/// Drawn on a 24-unit grid with a 1.5-unit stroke so they sit with the
/// instrument hairlines. Textual/directional glyphs mirror in RTL; optical
/// ones (camera, iris) never do.
enum AvaGlyphKind {
  camera,
  library,
  back,
  close,
  copy,
  share,
  speak,
  stop,
  search,
  pin,
  pinned,
  trash,
  settings,
  archive,
  layers,
  send,
  retry,
  more,
  eye,
  eyeOff,
  chevron,

  /// A document with a folded corner (PDF / file picker).
  document,

  /// A vertical scale with detent ticks: the agent's step trace / log.
  trace,

  /// Four-point compass of tool use: the agent mode.
  agent,

  /// A seven-sided aperture: the Home (look) destination.
  home,
  check,

  /// Magnifier with a plus: inspect / zoom.
  zoom,
  edit,

  /// Chevron pointing down (expand) / up (collapse).
  expand,
  collapse,
  mail,
  info,

  /// Globe meridians: answer / interface language.
  language,
}

const _directional = {AvaGlyphKind.back, AvaGlyphKind.send, AvaGlyphKind.chevron, AvaGlyphKind.trace};

class AvaGlyph extends StatelessWidget {
  const AvaGlyph(this.kind, {super.key, this.size = 22, this.color, this.strokeWidth});

  final AvaGlyphKind kind;
  final double size;
  final Color? color;
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF888888);
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    Widget glyph = CustomPaint(size: Size.square(size), painter: _GlyphPainter(kind, c, strokeWidth ?? 1.5));
    if (rtl && _directional.contains(kind)) {
      glyph = Transform.flip(flipX: true, child: glyph);
    }
    return ExcludeSemantics(
      child: SizedBox.square(dimension: size, child: glyph),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind, this.color, this.stroke);

  final AvaGlyphKind kind;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.scale(s);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    switch (kind) {
      case AvaGlyphKind.camera:
        final body = RRect.fromLTRBR(3, 7, 21, 19, const Radius.circular(1.5));
        canvas.drawRRect(body, p);
        canvas.drawLine(const Offset(8, 7), const Offset(9.5, 4.5), p);
        canvas.drawLine(const Offset(9.5, 4.5), const Offset(14.5, 4.5), p);
        canvas.drawLine(const Offset(14.5, 4.5), const Offset(16, 7), p);
        canvas.drawCircle(const Offset(12, 13), 3.6, p);
        canvas.drawCircle(const Offset(18, 9.6), 0.6, fill);
      case AvaGlyphKind.library:
        canvas.drawRect(const Rect.fromLTRB(4, 4, 20, 20), p);
        final path = Path()
          ..moveTo(4, 16.5)
          ..lineTo(9, 11.5)
          ..lineTo(13, 15.5)
          ..lineTo(15.5, 13)
          ..lineTo(20, 17.5);
        canvas.drawPath(path, p);
        canvas.drawCircle(const Offset(15.5, 8.5), 1.4, p);
      case AvaGlyphKind.back:
        canvas.drawLine(const Offset(19, 12), const Offset(5, 12), p);
        canvas.drawPath(
          Path()
            ..moveTo(10.5, 6.5)
            ..lineTo(5, 12)
            ..lineTo(10.5, 17.5),
          p,
        );
      case AvaGlyphKind.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), p);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), p);
      case AvaGlyphKind.copy:
        canvas.drawRect(const Rect.fromLTRB(8.5, 8.5, 19.5, 19.5), p);
        canvas.drawPath(
          Path()
            ..moveTo(15.5, 8.5)
            ..lineTo(15.5, 4.5)
            ..lineTo(4.5, 4.5)
            ..lineTo(4.5, 15.5)
            ..lineTo(8.5, 15.5),
          p,
        );
      case AvaGlyphKind.share:
        canvas.drawLine(const Offset(12, 3.5), const Offset(12, 15), p);
        canvas.drawPath(
          Path()
            ..moveTo(7.5, 8)
            ..lineTo(12, 3.5)
            ..lineTo(16.5, 8),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8, 11)
            ..lineTo(5, 11)
            ..lineTo(5, 20.5)
            ..lineTo(19, 20.5)
            ..lineTo(19, 11)
            ..lineTo(16, 11),
          p,
        );
      case AvaGlyphKind.speak:
        canvas.drawPath(
          Path()
            ..moveTo(4, 9.5)
            ..lineTo(7.5, 9.5)
            ..lineTo(12, 5.5)
            ..lineTo(12, 18.5)
            ..lineTo(7.5, 14.5)
            ..lineTo(4, 14.5)
            ..close(),
          p,
        );
        canvas.drawArc(const Rect.fromLTRB(10, 8, 18, 16), -0.9, 1.8, false, p);
        canvas.drawArc(const Rect.fromLTRB(9, 4.5, 21.5, 19.5), -0.95, 1.9, false, p);
      case AvaGlyphKind.stop:
        canvas.drawRect(const Rect.fromLTRB(7, 7, 17, 17), p);
        canvas.drawRect(const Rect.fromLTRB(10, 10, 14, 14), fill);
      case AvaGlyphKind.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6, p);
        canvas.drawLine(const Offset(15, 15), const Offset(20, 20), p);
      case AvaGlyphKind.pin:
      case AvaGlyphKind.pinned:
        final pin = Path()
          ..moveTo(12, 21)
          ..lineTo(12, 15)
          ..moveTo(7, 15)
          ..lineTo(17, 15)
          ..lineTo(15, 11)
          ..lineTo(15, 4)
          ..lineTo(9, 4)
          ..lineTo(9, 11)
          ..close();
        if (kind == AvaGlyphKind.pinned) {
          canvas.drawPath(
            Path()
              ..moveTo(7, 15)
              ..lineTo(17, 15)
              ..lineTo(15, 11)
              ..lineTo(15, 4)
              ..lineTo(9, 4)
              ..lineTo(9, 11)
              ..close(),
            fill,
          );
        }
        canvas.drawPath(pin, p);
      case AvaGlyphKind.trash:
        canvas.drawLine(const Offset(4.5, 6.5), const Offset(19.5, 6.5), p);
        canvas.drawPath(
          Path()
            ..moveTo(9, 6.5)
            ..lineTo(9.5, 4)
            ..lineTo(14.5, 4)
            ..lineTo(15, 6.5),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 6.5)
            ..lineTo(7.5, 20)
            ..lineTo(16.5, 20)
            ..lineTo(17.5, 6.5),
          p,
        );
        canvas.drawLine(const Offset(10.5, 10), const Offset(10.5, 16.5), p);
        canvas.drawLine(const Offset(13.5, 10), const Offset(13.5, 16.5), p);
      case AvaGlyphKind.settings:
        // Three detented sliders — instrument controls, not a cog.
        for (final (y, x) in [(6.0, 15.0), (12.0, 8.0), (18.0, 13.0)]) {
          canvas.drawLine(Offset(3.5, y), Offset(x - 2.2, y), p);
          canvas.drawLine(Offset(x + 2.2, y), Offset(20.5, y), p);
          canvas.drawCircle(Offset(x, y), 2.2, p);
        }
      case AvaGlyphKind.archive:
        // An index: plate edge + ruled lines.
        canvas.drawRect(const Rect.fromLTRB(4, 4, 20, 20), p);
        canvas.drawLine(const Offset(8, 4), const Offset(8, 20), p);
        canvas.drawLine(const Offset(11, 9), const Offset(17, 9), p);
        canvas.drawLine(const Offset(11, 12.5), const Offset(17, 12.5), p);
        canvas.drawLine(const Offset(11, 16), const Offset(15, 16), p);
      case AvaGlyphKind.layers:
        for (final dy in [0.0, 4.5, 9.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(12, 3 + dy)
              ..lineTo(21, 7.5 + dy)
              ..lineTo(12, 12 + dy)
              ..lineTo(3, 7.5 + dy)
              ..close(),
            p,
          );
        }
      case AvaGlyphKind.send:
        canvas.drawLine(const Offset(4, 12), const Offset(19, 12), p);
        canvas.drawPath(
          Path()
            ..moveTo(13, 6)
            ..lineTo(19, 12)
            ..lineTo(13, 18),
          p,
        );
      case AvaGlyphKind.retry:
        canvas.drawArc(const Rect.fromLTRB(5, 5, 19, 19), -math.pi * 0.35, math.pi * 1.6, false, p);
        canvas.drawPath(
          Path()
            ..moveTo(17.8, 3.6)
            ..lineTo(17.6, 8.2)
            ..lineTo(13.2, 7.6),
          p,
        );
      case AvaGlyphKind.more:
        for (final x in [6.0, 12.0, 18.0]) {
          canvas.drawCircle(Offset(x, 12), 1.25, fill);
        }
      case AvaGlyphKind.eye:
      case AvaGlyphKind.eyeOff:
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 12)
            ..quadraticBezierTo(12, 2.5, 21.5, 12)
            ..quadraticBezierTo(12, 21.5, 2.5, 12),
          p,
        );
        canvas.drawCircle(const Offset(12, 12), 3, p);
        if (kind == AvaGlyphKind.eyeOff) {
          canvas.drawLine(const Offset(4, 20), const Offset(20, 4), p);
        }
      case AvaGlyphKind.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(9.5, 6)
            ..lineTo(15.5, 12)
            ..lineTo(9.5, 18),
          p,
        );
      case AvaGlyphKind.document:
        canvas.drawPath(
          Path()
            ..moveTo(14, 3.5)
            ..lineTo(5.5, 3.5)
            ..lineTo(5.5, 20.5)
            ..lineTo(18.5, 20.5)
            ..lineTo(18.5, 8)
            ..lineTo(14, 3.5)
            ..lineTo(14, 8)
            ..lineTo(18.5, 8),
          p,
        );
        canvas.drawLine(const Offset(8.5, 12.5), const Offset(15.5, 12.5), p);
        canvas.drawLine(const Offset(8.5, 16), const Offset(13.5, 16), p);
      case AvaGlyphKind.trace:
        canvas.drawLine(const Offset(7, 3.5), const Offset(7, 20.5), p);
        for (final (y, w) in [(6.0, 11.0), (12.0, 7.0), (18.0, 9.0)]) {
          canvas.drawLine(Offset(7, y), Offset(7 + w, y), p);
        }
        canvas.drawRect(const Rect.fromLTWH(5.5, 10.5, 3, 3), fill);
      case AvaGlyphKind.agent:
        // An aperture ring with four detent ticks reaching out: looks, then acts.
        canvas.drawCircle(const Offset(12, 12), 4.5, p);
        for (final (a, b) in [
          (const Offset(12, 2.5), const Offset(12, 5.5)),
          (const Offset(12, 18.5), const Offset(12, 21.5)),
          (const Offset(2.5, 12), const Offset(5.5, 12)),
          (const Offset(18.5, 12), const Offset(21.5, 12)),
        ]) {
          canvas.drawLine(a, b, p);
        }
        canvas.drawCircle(const Offset(12, 12), 1.2, fill);
      case AvaGlyphKind.home:
        // The iris mark reduced to a heptagon inside a ring.
        canvas.drawCircle(const Offset(12, 12), 8.5, p);
        final hept = Path();
        for (var i = 0; i < 7; i++) {
          final a = -math.pi / 2 + i * 2 * math.pi / 7;
          final pt = Offset(12 + 4.2 * math.cos(a), 12 + 4.2 * math.sin(a));
          i == 0 ? hept.moveTo(pt.dx, pt.dy) : hept.lineTo(pt.dx, pt.dy);
        }
        hept.close();
        canvas.drawPath(hept, p);
      case AvaGlyphKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(5, 12.5)
            ..lineTo(10, 17.5)
            ..lineTo(19, 7),
          p,
        );
      case AvaGlyphKind.zoom:
        canvas.drawCircle(const Offset(10.5, 10.5), 6, p);
        canvas.drawLine(const Offset(15, 15), const Offset(20, 20), p);
        canvas.drawLine(const Offset(8, 10.5), const Offset(13, 10.5), p);
        canvas.drawLine(const Offset(10.5, 8), const Offset(10.5, 13), p);
      case AvaGlyphKind.edit:
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 19.5)
            ..lineTo(5.5, 15)
            ..lineTo(15.5, 5)
            ..lineTo(19, 8.5)
            ..lineTo(9, 18.5)
            ..close(),
          p,
        );
        canvas.drawLine(const Offset(13.5, 7), const Offset(17, 10.5), p);
      case AvaGlyphKind.expand:
        canvas.drawPath(
          Path()
            ..moveTo(6, 9.5)
            ..lineTo(12, 15.5)
            ..lineTo(18, 9.5),
          p,
        );
      case AvaGlyphKind.collapse:
        canvas.drawPath(
          Path()
            ..moveTo(6, 14.5)
            ..lineTo(12, 8.5)
            ..lineTo(18, 14.5),
          p,
        );
      case AvaGlyphKind.mail:
        canvas.drawRect(const Rect.fromLTRB(3.5, 6, 20.5, 18), p);
        canvas.drawPath(
          Path()
            ..moveTo(3.5, 6.5)
            ..lineTo(12, 13)
            ..lineTo(20.5, 6.5),
          p,
        );
      case AvaGlyphKind.info:
        canvas.drawCircle(const Offset(12, 12), 8.5, p);
        canvas.drawLine(const Offset(12, 11), const Offset(12, 16.5), p);
        canvas.drawCircle(const Offset(12, 7.8), 0.9, fill);
      case AvaGlyphKind.language:
        canvas.drawCircle(const Offset(12, 12), 8.5, p);
        canvas.drawOval(const Rect.fromLTRB(8, 3.5, 16, 20.5), p);
        canvas.drawLine(const Offset(3.5, 12), const Offset(20.5, 12), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.kind != kind || old.color != color || old.stroke != stroke;
}
