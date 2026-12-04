import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';
import 'glyphs.dart';

/// 1px hairline. Surfaces are separated by these, not by shadows.
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({super.key, this.strong = false, this.indent = 0, this.vertical = false});
  final bool strong;
  final double indent;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    final color = strong ? p.lineStrong : p.hairline;
    if (vertical) return Container(width: 1, color: color);
    return Padding(
      padding: EdgeInsetsDirectional.only(start: indent),
      child: Container(height: 1, color: color),
    );
  }
}

/// Small mono/micro section label with a trailing hairline rule — the atlas
/// "running head".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.index, this.trailing});
  final String text;
  final String? index;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (index != null) ...[
            Text(index!, style: ava.text.data.copyWith(color: ava.palette.textTertiary)),
            const SizedBox(width: AvaSpace.s2),
          ],
          Flexible(flex: 0, child: Text(ava.text.microCase(text), style: ava.text.micro)),
          const SizedBox(width: AvaSpace.s3),
          const Expanded(child: HairlineDivider()),
          if (trailing != null) ...[const SizedBox(width: AvaSpace.s3), trailing!],
        ],
      ),
    );
  }
}

/// Focus/hover/press handling shared by every custom control, with an Ion
/// focus ring, keyboard activation and a 48dp minimum target.
class AvaPressable extends StatefulWidget {
  const AvaPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.semanticHint,
    this.selected,
    this.toggled,
    this.minSize = const Size(48, 48),
    this.radius = AvaRadius.control,
    this.onLongPress,
    this.excludeChildSemantics = false,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final String? semanticLabel;
  final String? semanticHint;
  final bool? selected;
  final bool? toggled;
  final Size minSize;
  final double radius;
  final bool excludeChildSemantics;

  @override
  State<AvaPressable> createState() => _AvaPressableState();
}

class _AvaPressableState extends State<AvaPressable> {
  bool _focused = false;
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    final enabled = widget.onTap != null;
    final child = widget.excludeChildSemantics ? ExcludeSemantics(child: widget.child) : widget.child;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      hint: widget.semanticHint,
      selected: widget.selected,
      toggled: widget.toggled,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                },
          onLongPress: widget.onLongPress,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.minSize.width, minHeight: widget.minSize.height),
            child: AnimatedOpacity(
              duration: context.motion(AvaDurations.instant),
              opacity: !enabled ? 0.4 : (_pressed ? 0.72 : 1),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: _focused
                      ? Border.all(color: p.focusRing, width: 2)
                      : (_hovered ? Border.all(color: p.hairline) : null),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum AvaButtonTone { primary, quiet, danger }

/// Buttons. Primary = Ion fill (human action). Quiet = text with a hairline
/// underline. Danger = quiet in the danger tone, for destructive actions.
class AvaButton extends StatelessWidget {
  const AvaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = AvaButtonTone.primary,
    this.glyph,
    this.busy = false,
    this.expand = false,
    this.semanticHint,
  });

  const AvaButton.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.expand = false,
    this.semanticHint,
  }) : tone = AvaButtonTone.quiet,
       busy = false;

  final String label;
  final VoidCallback? onPressed;
  final AvaButtonTone tone;
  final AvaGlyphKind? glyph;
  final bool busy;
  final bool expand;
  final String? semanticHint;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final primary = tone == AvaButtonTone.primary;
    final fg = switch (tone) {
      AvaButtonTone.primary => p.onIon,
      AvaButtonTone.quiet => p.textPrimary,
      AvaButtonTone.danger => p.danger,
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (glyph != null) ...[AvaGlyph(glyph!, size: 18, color: fg), const SizedBox(width: AvaSpace.s2)],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: ava.text.label.copyWith(color: fg),
          ),
        ),
        if (busy) ...[const SizedBox(width: AvaSpace.s3), _DetentTicks(color: fg)],
      ],
    );
    return AvaPressable(
      onTap: busy ? null : onPressed,
      semanticLabel: label,
      semanticHint: semanticHint,
      excludeChildSemantics: true,
      child: Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: primary ? AvaSpace.s5 : AvaSpace.s2,
          vertical: AvaSpace.s3,
        ),
        decoration: primary
            ? BoxDecoration(color: p.ion, borderRadius: BorderRadius.circular(AvaRadius.control))
            : null,
        child: primary
            ? content
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: tone == AvaButtonTone.danger ? p.danger : p.lineStrong)),
                ),
                child: Padding(padding: const EdgeInsetsDirectional.only(bottom: 3), child: content),
              ),
      ),
    );
  }
}

/// Three ticks that light in sequence — honest "working" inside a button.
class _DetentTicks extends StatefulWidget {
  const _DetentTicks({required this.color});
  final Color color;
  @override
  State<_DetentTicks> createState() => _DetentTicksState();
}

class _DetentTicksState extends State<_DetentTicks> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1260));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final step = (_c.value * 3).floor();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            return Container(
              width: 2,
              height: 10,
              margin: const EdgeInsetsDirectional.only(start: 3),
              color: widget.color.withValues(alpha: i <= step ? 1 : 0.3),
            );
          }),
        );
      },
    );
  }
}

/// A glyph-only button with a mandatory semantic label (48dp target).
class GlyphButton extends StatelessWidget {
  const GlyphButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.color,
    this.selected,
  });

  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: AvaPressable(
        onTap: onPressed,
        semanticLabel: label,
        selected: selected,
        child: SizedBox.square(
          dimension: 48,
          child: Center(child: AvaGlyph(glyph, color: color ?? p.textPrimary)),
        ),
      ),
    );
  }
}

/// Glyph + small label tool, used in plate tool rows.
class ToolButton extends StatelessWidget {
  const ToolButton({super.key, required this.glyph, required this.label, required this.onPressed, this.active = false});
  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final color = active ? ava.palette.ion : ava.palette.textPrimary;
    return AvaPressable(
      onTap: onPressed,
      semanticLabel: label,
      toggled: active ? true : null,
      excludeChildSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: AvaSpace.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AvaGlyph(glyph, size: 18, color: color),
            const SizedBox(width: AvaSpace.s2),
            Flexible(
              child: Text(label, style: ava.text.label.copyWith(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

class RailTool {
  const RailTool(this.glyph, this.label, this.onTap, {this.active = false, this.semanticLabel});
  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final String? semanticLabel;
}

/// A ruled strip of equal tool cells (glyph over micro label), separated by
/// hairlines — the plate's instrument rail.
class ToolRail extends StatelessWidget {
  const ToolRail({super.key, required this.tools});
  final List<RailTool> tools;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Container(
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: p.hairline)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in tools.indexed) ...[
              if (i > 0) const HairlineDivider(vertical: true),
              Expanded(
                child: AvaPressable(
                  onTap: t.onTap,
                  semanticLabel: t.semanticLabel ?? t.label,
                  toggled: t.active ? true : null,
                  excludeChildSemantics: true,
                  radius: 0,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3, horizontal: AvaSpace.s1),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        AvaGlyph(t.glyph, size: 20, color: t.active ? p.ion : p.textPrimary),
                        const SizedBox(height: AvaSpace.s1),
                        Text(
                          ava.text.microCase(t.label),
                          textAlign: TextAlign.center,
                          style: ava.text.micro.copyWith(
                            color: t.active ? p.ion : p.textSecondary,
                            letterSpacing: ava.text.isArabic ? 0 : 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Instrument-style segmented selector: hairline frame, Ion underline on the
/// selected option. Wraps under large text scales instead of overflowing.
class AvaSegmented<T> extends StatelessWidget {
  const AvaSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.semanticLabel,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Wrap(
        spacing: 0,
        runSpacing: AvaSpace.s1,
        children: [
          for (final (v, label) in options)
            AvaPressable(
              onTap: () => onChanged(v),
              semanticLabel: label,
              selected: v == value,
              excludeChildSemantics: true,
              radius: AvaRadius.instrument,
              child: AnimatedContainer(
                duration: context.motion(AvaDurations.quick),
                curve: AvaCurves.standard,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s4, vertical: AvaSpace.s3),
                decoration: BoxDecoration(
                  color: v == value ? p.raised : null,
                  border: Border(
                    bottom: BorderSide(color: v == value ? p.ion : p.hairline, width: v == value ? 2 : 1),
                  ),
                ),
                child: Text(label, style: ava.text.label.copyWith(color: v == value ? p.textPrimary : p.textSecondary)),
              ),
            ),
        ],
      ),
    );
  }
}

/// A stepped (detented) value control — an instrument dial laid flat.
class DetentSlider extends StatelessWidget {
  const DetentSlider({
    super.key,
    required this.value,
    required this.steps,
    required this.onChanged,
    required this.semanticLabel,
    required this.format,
  });

  final double value;
  final List<double> steps;
  final ValueChanged<double> onChanged;
  final String semanticLabel;
  final String Function(double) format;

  int get _index {
    var best = 0;
    for (var i = 0; i < steps.length; i++) {
      if ((steps[i] - value).abs() < (steps[best] - value).abs()) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final idx = _index;
    void set(int i) => onChanged(steps[i.clamp(0, steps.length - 1)]);
    return Semantics(
      label: semanticLabel,
      value: format(steps[idx]),
      increasedValue: idx < steps.length - 1 ? format(steps[idx + 1]) : null,
      decreasedValue: idx > 0 ? format(steps[idx - 1]) : null,
      onIncrease: idx < steps.length - 1 ? () => set(idx + 1) : null,
      onDecrease: idx > 0 ? () => set(idx - 1) : null,
      slider: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            int hit(double dx) {
              final local = Directionality.of(context) == TextDirection.rtl ? w - dx : dx;
              return ((local / w) * (steps.length - 1)).round().clamp(0, steps.length - 1);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => set(hit(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) {
                final i = hit(d.localPosition.dx);
                if (i != idx) {
                  HapticFeedback.selectionClick();
                  set(i);
                }
              },
              child: SizedBox(
                height: 48,
                child: CustomPaint(
                  painter: _DetentPainter(
                    count: steps.length,
                    index: idx,
                    rtl: Directionality.of(context) == TextDirection.rtl,
                    track: p.hairline,
                    tick: p.lineStrong,
                    active: p.ion,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DetentPainter extends CustomPainter {
  _DetentPainter({
    required this.count,
    required this.index,
    required this.rtl,
    required this.track,
    required this.tick,
    required this.active,
  });
  final int count;
  final int index;
  final bool rtl;
  final Color track;
  final Color tick;
  final Color active;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const inset = 8.0;
    final w = size.width - inset * 2;
    double x(int i) {
      final t = count == 1 ? 0.0 : i / (count - 1);
      return inset + (rtl ? 1 - t : t) * w;
    }

    canvas.drawLine(Offset(inset, y), Offset(size.width - inset, y), Paint()..color = track);
    canvas.drawLine(
      Offset(x(0), y),
      Offset(x(index), y),
      Paint()
        ..color = active
        ..strokeWidth = 2,
    );
    for (var i = 0; i < count; i++) {
      final major = i == 0 || i == count - 1 || i == (count - 1) ~/ 2;
      canvas.drawLine(
        Offset(x(i), y - (major ? 9 : 6)),
        Offset(x(i), y + (major ? 9 : 6)),
        Paint()
          ..color = i <= index ? active : tick
          ..strokeWidth = 1,
      );
    }
    final cx = x(index);
    canvas.drawRect(Rect.fromCenter(center: Offset(cx, y), width: 10, height: 22), Paint()..color = active);
  }

  @override
  bool shouldRepaint(_DetentPainter old) =>
      old.index != index || old.count != count || old.rtl != rtl || old.active != active;
}

/// Top bar: no Material AppBar. Start slot, centred mono title, end actions,
/// and a hairline under it.
class AvaTopBar extends StatelessWidget {
  const AvaTopBar({super.key, this.leading, this.title, this.actions = const []});
  final Widget? leading;
  final Widget? title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                if (leading != null) title == null ? Flexible(child: leading!) : leading!,
                const SizedBox(width: AvaSpace.s2),
                if (title != null) Expanded(child: title!) else const Spacer(),
                ...actions,
              ],
            ),
          ),
        ),
        const HairlineDivider(),
      ],
    );
  }
}

/// Underline-only field with a micro label above, atlas-form style.
class AvaTextField extends StatelessWidget {
  const AvaTextField({
    super.key,
    required this.label,
    required this.controller,
    this.keyboardType,
    this.obscure = false,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.suffix,
    this.hint,
    this.textDirection,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscure;
  final String? Function(String?)? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final String? hint;
  final TextDirection? textDirection;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Text(ava.text.microCase(label), style: ava.text.micro)),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            obscureText: obscure,
            validator: validator,
            autofillHints: autofillHints,
            textInputAction: textInputAction,
            onFieldSubmitted: onSubmitted,
            textDirection: textDirection,
            style: ava.text.bodyL,
            cursorWidth: 1.5,
            decoration: InputDecoration(
              hintText: hint,
              suffixIcon: suffix,
              suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
          ),
        ),
      ],
    );
  }
}

/// Our dialog: a raised panel with a hairline frame, display-serif question
/// and two explicit actions. No Material AlertDialog.
Future<bool> showAvaConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  required String cancel,
  bool destructive = true,
}) async {
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancel,
    barrierColor: AvaTheme.of(context).palette.scrim,
    transitionDuration: context.motion(AvaDurations.base),
    pageBuilder: (context, _, _) {
      final ava = AvaTheme.of(context);
      final p = ava.palette;
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: Container(
                  decoration: BoxDecoration(
                    color: p.raised,
                    border: Border.all(color: p.hairline),
                    borderRadius: BorderRadius.circular(AvaRadius.instrument),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 24, height: 2, color: destructive ? p.danger : p.ion),
                        const SizedBox(height: AvaSpace.s4),
                        Text(title, style: ava.text.displayM),
                        const SizedBox(height: AvaSpace.s3),
                        Text(body, style: ava.text.body.copyWith(color: p.textSecondary)),
                        const SizedBox(height: AvaSpace.s5),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: AvaSpace.s4,
                          runSpacing: AvaSpace.s2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            AvaButton.quiet(label: cancel, onPressed: () => Navigator.of(context).pop(false)),
                            AvaButton(
                              label: confirm,
                              tone: destructive ? AvaButtonTone.danger : AvaButtonTone.primary,
                              onPressed: () => Navigator.of(context).pop(true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: AvaCurves.focus),
      child: ScaleTransition(
        scale: Tween(
          begin: context.reduceMotion ? 1.0 : 0.98,
          end: 1.0,
        ).animate(CurvedAnimation(parent: anim, curve: AvaCurves.settle)),
        child: child,
      ),
    ),
  );
  return result ?? false;
}

/// Minimal toast: a hairline-framed strip near the bottom, announced to
/// screen readers.
void showAvaToast(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final ava = AvaTheme.of(context);
  SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context));
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: ava.palette.raised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AvaRadius.instrument),
        side: BorderSide(color: ava.palette.hairline),
      ),
      content: Text(message, style: ava.text.small.copyWith(color: ava.palette.textPrimary)),
      duration: const Duration(seconds: 3),
    ),
  );
}

/// Bottom sheet in the instrument idiom: a raised panel with a hairline top
/// edge and a short grip, no shadow, small radii. [heightFactor] caps the
/// panel's height (it still shrinks to fit shorter content).
Future<T?> showAvaSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required String semanticLabel,
  double heightFactor = 0.88,
}) {
  final p = AvaTheme.of(context).palette;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    elevation: 0,
    backgroundColor: p.raised,
    barrierColor: p.scrim,
    barrierLabel: semanticLabel,
    showDragHandle: false,
    sheetAnimationStyle: context.reduceMotion
        ? const AnimationStyle(duration: AvaDurations.reducedMax, reverseDuration: AvaDurations.reducedMax)
        : null,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AvaRadius.instrument)),
      side: BorderSide(color: p.hairline),
    ),
    builder: (context) {
      final mq = MediaQuery.of(context);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * heightFactor),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: semanticLabel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(top: AvaSpace.s2),
                child: Center(child: Container(width: 28, height: 2, color: p.lineStrong)),
              ),
              Flexible(child: builder(context)),
            ],
          ),
        ),
      );
    },
  );
}
