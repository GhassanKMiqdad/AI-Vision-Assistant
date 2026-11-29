import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../motion/motion.dart';
import '../theme/tokens.g.dart';

/// "Focus pull": the incoming page enters slightly scaled (1.02) and blurred,
/// then resolves sharp. The outgoing page recedes (dims, scales to 0.985).
/// Blur is applied only while the transition runs. Reduced motion collapses
/// everything to a ≤120 ms crossfade.
class FocusPullPage<T> extends CustomTransitionPage<T> {
  FocusPullPage({required super.child, required bool reduced, super.key, super.name, super.arguments})
    : super(
        transitionDuration: reduced ? AvaDurations.reducedMax : AvaDurations.deliberate,
        reverseTransitionDuration: reduced ? AvaDurations.reducedMax : AvaDurations.base,
        transitionsBuilder: (context, animation, secondary, child) {
          if (reduced) return FadeTransition(opacity: animation, child: child);
          return _FocusPull(animation: animation, secondary: secondary, child: child);
        },
      );
}

class _FocusPull extends StatelessWidget {
  const _FocusPull({required this.animation, required this.secondary, required this.child});
  final Animation<double> animation;
  final Animation<double> secondary;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final enter = CurvedAnimation(parent: animation, curve: AvaCurves.focus, reverseCurve: AvaCurves.exit);
    final recede = CurvedAnimation(parent: secondary, curve: AvaCurves.standard);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, recede]),
      child: child,
      builder: (context, child) {
        final t = enter.value;
        final blur = (1 - t) * AvaMotion.focusBlur;
        final scale = AvaMotion.focusScale - (AvaMotion.focusScale - 1) * t - recede.value * 0.015;
        Widget out = Transform.scale(scale: scale, child: child);
        if (blur > 0.05) {
          out = ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: out,
          );
        }
        return Opacity(opacity: (t * (1 - recede.value * 0.35)).clamp(0.0, 1.0), child: out);
      },
    );
  }
}
