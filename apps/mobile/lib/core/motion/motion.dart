import 'package:flutter/animation.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.g.dart';

Cubic _cubic(List<double> p) => Cubic(p[0], p[1], p[2], p[3]);

/// Easings from `tokens.json → motion.easing`.
abstract final class AvaCurves {
  static final Cubic standard = _cubic(AvaEasingPoints.standard);
  static final Cubic focus = _cubic(AvaEasingPoints.focus);
  static final Cubic settle = _cubic(AvaEasingPoints.settle);
  static final Cubic shutter = _cubic(AvaEasingPoints.shutter);
  static final Cubic exit = _cubic(AvaEasingPoints.exit);
}

/// Resolved reduced-motion preference for the subtree.
///
/// The user setting is `system | on | off`; `system` honours
/// `MediaQuery.disableAnimations` (iOS Reduce Motion, Android "Remove
/// animations").
class AvaMotion extends InheritedWidget {
  const AvaMotion({super.key, required this.reduced, required super.child});

  final bool reduced;

  static bool reducedOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AvaMotion>();
    return scope?.reduced ?? MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  /// Clamps a duration to the reduced-motion ceiling (≤ 120 ms crossfade).
  static Duration duration(BuildContext context, Duration d) {
    if (!reducedOf(context)) return d;
    return d > AvaDurations.reducedMax ? AvaDurations.reducedMax : d;
  }

  @override
  bool updateShouldNotify(AvaMotion oldWidget) => reduced != oldWidget.reduced;
}

extension AvaMotionContext on BuildContext {
  bool get reduceMotion => AvaMotion.reducedOf(this);
  Duration motion(Duration d) => AvaMotion.duration(this, d);
}
