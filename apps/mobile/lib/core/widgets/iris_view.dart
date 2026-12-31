import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';

/// The system state machine the Iris renders (CREATIVE_DIRECTION §3.1).
enum IrisState { idle, armed, ingest, analysing, resolved, error }

extension IrisStateX on IrisState {
  double get aperture => switch (this) {
    IrisState.idle => AvaIrisApertures.idle,
    IrisState.armed => AvaIrisApertures.armed,
    IrisState.ingest => AvaIrisApertures.ingest,
    IrisState.analysing => AvaIrisApertures.analysing,
    IrisState.resolved => AvaIrisApertures.resolved,
    IrisState.error => AvaIrisApertures.error,
  };

  String describe(AppLocalizations l) => switch (this) {
    IrisState.idle => l.irisIdle,
    IrisState.armed => l.irisArmed,
    IrisState.ingest => l.irisIngest,
    IrisState.analysing => l.irisAnalysing,
    IrisState.resolved => l.irisResolved,
    IrisState.error => l.irisError,
  };

  String status(AppLocalizations l) => switch (this) {
    IrisState.idle => l.statusIdle,
    IrisState.armed => l.statusArmed,
    IrisState.ingest => l.statusIngest,
    IrisState.analysing => l.statusAnalysing,
    IrisState.resolved => l.statusResolved,
    IrisState.error => l.statusError,
  };
}

/// Seven-blade aperture, painted in 2.5D. It is both the system-state
/// indicator and (when [onTap] is set) the capture target.
///
/// * idle: nearly closed with a 6 s breath
/// * armed: opens to ≈f/5.6
/// * ingest: snaps open with `shutter` easing, then settles
/// * analysing: blades step-rotate in 1/7 turns (detents) + Lumen scan ring
/// * resolved: holds open
/// * error: closes halfway with one small tremor; ring turns danger
///
/// Reduced motion: a static glyph at the state's aperture plus a text status.
/// Rotation is optical and never mirrors in RTL.
class IrisView extends StatefulWidget {
  const IrisView({
    super.key,
    required this.state,
    this.size = 160,
    this.showStatus = false,
    this.onTap,
    this.onPressChanged,
    this.semanticLabel,
    this.semanticHint,
  });

  final IrisState state;
  final double size;

  /// Shows the mono status line under the iris (always on in reduced motion
  /// when [showStatus] is true).
  final bool showStatus;
  final VoidCallback? onTap;

  /// Press-down/up, so a capture target can arm while held.
  final ValueChanged<bool>? onPressChanged;
  final String? semanticLabel;
  final String? semanticHint;

  @override
  State<IrisView> createState() => _IrisViewState();
}

class _IrisViewState extends State<IrisView> with TickerProviderStateMixin {
  late final AnimationController _aperture = AnimationController(vsync: this, value: widget.state.aperture);
  late final AnimationController _breath = AnimationController(vsync: this, duration: AvaDurations.breath);
  late final AnimationController _detent = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520 * AvaMotion.detentSteps),
  );
  late final AnimationController _tremor = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  bool _reduced = false;
  double _detentBase = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = context.reduceMotion;
    if (reduced != _reduced) {
      _reduced = reduced;
      _syncLoops();
      if (reduced) _aperture.value = widget.state.aperture;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncLoops();
    });
  }

  @override
  void didUpdateWidget(IrisView old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _transition(old.state, widget.state);
  }

  void _transition(IrisState from, IrisState to) {
    if (from == IrisState.analysing) {
      // Freeze the blades on the detent they reached, so leaving analysis
      // doesn't snap the rotation back.
      _detentBase = _detentAngle(_detent.value) + _detentBase;
    }
    if (_reduced) {
      _aperture.value = to.aperture;
      _syncLoops();
      return;
    }
    switch (to) {
      case IrisState.ingest:
        _aperture.animateTo(1, duration: AvaDurations.quick, curve: AvaCurves.shutter).whenCompleteOrCancel(() {
          if (mounted && widget.state == IrisState.ingest) {
            _aperture.animateTo(0.9, duration: AvaDurations.deliberate, curve: AvaCurves.settle);
          }
        });
      case IrisState.armed:
        _aperture.animateTo(to.aperture, duration: AvaDurations.base, curve: AvaCurves.focus);
      case IrisState.error:
        _aperture.animateTo(to.aperture, duration: AvaDurations.base, curve: AvaCurves.standard);
        _tremor.forward(from: 0);
      case IrisState.idle:
      case IrisState.analysing:
      case IrisState.resolved:
        _aperture.animateTo(to.aperture, duration: AvaDurations.deliberate, curve: AvaCurves.settle);
    }
    _syncLoops();
  }

  void _syncLoops() {
    final s = widget.state;
    if (!_reduced && s == IrisState.idle) {
      if (!_breath.isAnimating) _breath.repeat();
    } else {
      _breath.stop();
    }
    if (!_reduced && s == IrisState.analysing) {
      if (!_detent.isAnimating) _detent.repeat();
    } else {
      _detent.stop();
      _detent.value = 0;
    }
  }

  /// Stepped rotation: each 1/7 turn moves in the first 45% of its slot with
  /// shutter easing, then holds — a lens detent, not a spinner.
  static double _detentAngle(double t) {
    const steps = AvaMotion.detentSteps;
    final pos = t * steps;
    final step = pos.floor();
    final frac = pos - step;
    final move = AvaCurves.shutter.transform((frac / 0.45).clamp(0.0, 1.0));
    return (step + move) * 2 * math.pi / steps;
  }

  @override
  void dispose() {
    _aperture.dispose();
    _breath.dispose();
    _detent.dispose();
    _tremor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final l = context.l10n;
    final p = ava.palette;
    final s = widget.state;

    final ringColor = switch (s) {
      IrisState.idle => p.lineStrong,
      IrisState.armed => p.ion,
      IrisState.ingest || IrisState.analysing || IrisState.resolved => p.lumen,
      IrisState.error => p.danger,
    };

    Widget iris = SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_aperture, _breath, _detent, _tremor]),
          builder: (context, _) {
            final breath = s == IrisState.idle && !_reduced ? math.sin(_breath.value * 2 * math.pi) * 0.035 : 0.0;
            final tremor = _tremor.isAnimating
                ? math.sin(_tremor.value * math.pi * 6) * (1 - _tremor.value) * 0.06
                : 0.0;
            final rotation = s == IrisState.analysing && !_reduced
                ? _detentBase + _detentAngle(_detent.value)
                : _detentBase;
            return CustomPaint(
              painter: IrisPainter(
                aperture: (_aperture.value + breath).clamp(0.0, 1.0),
                rotation: rotation + tremor,
                scan: s == IrisState.analysing && !_reduced ? _detent.value * 2 * math.pi : null,
                ringColor: ringColor,
                palette: p,
                highContrast: ava.isHighContrast,
                dark: ava.isDark,
              ),
            );
          },
        ),
      ),
    );

    if (widget.onTap != null) {
      iris = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => widget.onPressChanged?.call(true),
        onTapUp: (_) => widget.onPressChanged?.call(false),
        onTapCancel: () => widget.onPressChanged?.call(false),
        child: iris,
      );
    }

    final showStatus = widget.showStatus;
    final label = widget.semanticLabel ?? s.describe(l);
    return Semantics(
      container: true,
      label: label,
      hint: widget.semanticHint,
      button: widget.onTap != null,
      image: widget.onTap == null,
      liveRegion: true,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iris,
            if (showStatus) ...[
              const SizedBox(height: AvaSpace.s3),
              Text(
                ava.text.microCase(s.status(l)),
                key: const ValueKey('iris-status'),
                style: ava.text.micro.copyWith(color: s == IrisState.error ? p.danger : p.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class IrisPainter extends CustomPainter {
  IrisPainter({
    required this.aperture,
    required this.rotation,
    required this.scan,
    required this.ringColor,
    required this.palette,
    required this.highContrast,
    required this.dark,
  });

  final double aperture;
  final double rotation;
  final double? scan;
  final Color ringColor;
  final AvaPalette palette;
  final bool highContrast;
  final bool dark;

  static const int blades = AvaIrisApertures.blades;
  static const double _alpha = 2 * math.pi / blades;

  /// Light falls from the top-start of the instrument (screen space).
  static const double _lightAngle = -math.pi * 0.72;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final housing = outer * 0.94;
    final rimR = housing * 0.86;
    final unit = math.max(0.6, outer / 80);
    final r = _lerp(rimR * 0.07, rimR * 0.88, aperture);

    final p = palette;

    // Housing — a machined ring with a tonal step, plus detent ticks.
    canvas.drawCircle(c, outer, Paint()..color = p.surface);
    canvas.drawCircle(
      c,
      outer - unit * 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit
        ..color = p.hairline,
    );
    for (var i = 0; i < blades; i++) {
      final a = -math.pi / 2 + i * _alpha;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (housing + (outer - housing) * 0.2),
        c + dir * (outer - unit * 1.6),
        Paint()
          ..color = p.lineStrong
          ..strokeWidth = unit * 0.9,
      );
    }

    // State ring between housing and blades.
    final ringR = (housing + rimR) / 2;
    final ringW = math.max(1.0, (housing - rimR) * 0.34);
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW
        ..color = ringColor.withValues(alpha: scan != null ? 0.22 : (highContrast ? 1 : 0.85)),
    );
    if (scan != null) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: ringR),
        scan! - math.pi / 2,
        math.pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW
          ..strokeCap = StrokeCap.round
          ..color = ringColor,
      );
    }

    // Blade well.
    canvas.drawCircle(c, rimR, Paint()..color = p.sunken);

    // Blade geometry (see docs): tangent lines to the opening circle form a
    // heptagon; curved seams continue each line to the rim.
    final rot = rotation + aperture * 0.9 - math.pi / 2;
    final a = r * math.tan(_alpha / 2);
    final tF = math.sqrt(math.max(0, rimR * rimR - r * r));
    final v = List<Offset>.filled(blades, Offset.zero);
    final f = List<Offset>.filled(blades, Offset.zero);
    final ctrl = List<Offset>.filled(blades, Offset.zero);
    for (var i = 0; i < blades; i++) {
      final th = rot + i * _alpha;
      final n = Offset(math.cos(th), math.sin(th));
      final d = Offset(-math.sin(th), math.cos(th));
      final pt = c + n * r;
      v[i] = pt + d * a;
      f[i] = pt + d * tF;
      final mid = (v[i] + f[i]) / 2;
      ctrl[i] = mid + n * ((tF - a) * 0.22);
    }

    // Obsidian: anodised graphite. Paper: ink-dark blades, like a real
    // diaphragm laid on a light table.
    final bladeLight = dark
        ? Color.lerp(p.raised, p.textPrimary, 0.30)!
        : Color.lerp(p.lineStrong, p.textSecondary, 0.2)!;
    final bladeDark = dark ? Color.lerp(p.sunken, p.raised, 0.15)! : Color.lerp(p.textSecondary, p.textPrimary, 0.6)!;
    final rect = Rect.fromCircle(center: c, radius: rimR);

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    for (var i = 0; i < blades; i++) {
      final prev = (i - 1 + blades) % blades;
      final startAngle = math.atan2(f[i].dy - c.dy, f[i].dx - c.dx);
      final path = Path()
        ..moveTo(v[prev].dx, v[prev].dy)
        ..lineTo(v[i].dx, v[i].dy)
        ..quadraticBezierTo(ctrl[i].dx, ctrl[i].dy, f[i].dx, f[i].dy)
        ..arcTo(rect, startAngle, -_alpha, false)
        ..quadraticBezierTo(ctrl[prev].dx, ctrl[prev].dy, v[prev].dx, v[prev].dy)
        ..close();

      final midAngle = rot + i * _alpha;
      final lit = 0.5 + 0.5 * math.cos(midAngle - _lightAngle);
      final base = Color.lerp(bladeDark, bladeLight, 0.15 + lit * 0.85)!;
      final edge = (v[prev] + v[i]) / 2;
      final rimPoint = c + Offset(math.cos(midAngle + _alpha * 0.4), math.sin(midAngle + _alpha * 0.4)) * rimR;
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(colors: [Color.lerp(base, bladeLight, 0.35)!, Color.lerp(base, bladeDark, 0.55)!])
              .createShader(Rect.fromPoints(edge, rimPoint)),
      );

      // Seam: a lit edge and a shadow edge give the blades thickness.
      final seam = Path()
        ..moveTo(v[i].dx, v[i].dy)
        ..quadraticBezierTo(ctrl[i].dx, ctrl[i].dy, f[i].dx, f[i].dy);
      canvas.drawPath(
        seam,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 1.4
          ..color = const Color(0xFF000000).withValues(alpha: dark ? 0.45 : 0.16),
      );
      canvas.drawPath(
        seam.shift(Offset(math.cos(midAngle), math.sin(midAngle)) * unit * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 0.6
          ..color = (highContrast ? p.lineStrong : p.textPrimary).withValues(alpha: highContrast ? 0.8 : 0.16),
      );
    }
    canvas.restore();

    // Opening: the glass. A sunken heptagon with one faint glint.
    final opening = Path()..addPolygon(v, true);
    canvas.drawPath(opening, Paint()..color = p.sunken);
    canvas.drawPath(
      opening,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF000000).withValues(alpha: dark ? 0.6 : 0.25),
    );
    if (r > rimR * 0.2) {
      canvas.save();
      canvas.clipPath(opening);
      final g = c + Offset(math.cos(_lightAngle), math.sin(_lightAngle)) * r * 0.45;
      canvas.drawOval(
        Rect.fromCenter(center: g, width: r * 0.55, height: r * 0.28),
        Paint()..color = p.textPrimary.withValues(alpha: dark ? 0.06 : 0.1),
      );
      canvas.restore();
    }

    // Rim light — the one permitted gradient.
    canvas.drawCircle(
      c,
      rimR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * 1.1
        ..shader = SweepGradient(
          transform: const GradientRotation(_lightAngle - math.pi / 2),
          colors: [
            p.textPrimary.withValues(alpha: 0.0),
            p.textPrimary.withValues(alpha: dark ? 0.0 : 0.0),
            p.textPrimary.withValues(alpha: dark ? 0.8 : 0.5),
            p.textPrimary.withValues(alpha: 0.0),
            p.textPrimary.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.12, 0.25, 0.42, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: rimR)),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  bool shouldRepaint(IrisPainter old) =>
      old.aperture != aperture ||
      old.rotation != rotation ||
      old.scan != scan ||
      old.ringColor != ringColor ||
      old.palette != palette;
}

/// Monochrome iris mark for small sizes (answers, provenance) — the machine's
/// voice glyph, drawn in Iris violet by default.
class IrisGlyph extends StatelessWidget {
  const IrisGlyph({super.key, this.size = 16, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AvaTheme.of(context).palette.iris;
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _IrisGlyphPainter(c)),
    );
  }
}

class _IrisGlyphPainter extends CustomPainter {
  _IrisGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final R = size.shortestSide / 2 - 0.75;
    final r = R * 0.42;
    const n = IrisPainter.blades;
    const alpha = 2 * math.pi / n;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, size.width / 14)
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(c, R, paint);
    final a = r * math.tan(alpha / 2);
    final tF = math.sqrt(R * R - r * r);
    final pts = <Offset>[];
    for (var i = 0; i < n; i++) {
      final th = -math.pi / 2 + i * alpha;
      final nn = Offset(math.cos(th), math.sin(th));
      final d = Offset(-math.sin(th), math.cos(th));
      final v = c + nn * r + d * a;
      pts.add(v);
      canvas.drawLine(v, c + nn * r + d * tF, paint);
    }
    canvas.drawPath(Path()..addPolygon(pts, true), paint);
  }

  @override
  bool shouldRepaint(_IrisGlyphPainter old) => old.color != color;
}
