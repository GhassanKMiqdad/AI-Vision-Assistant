import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/ava_typography.dart';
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
              opacity: !enabled ? 0.45 : (_pressed ? 0.72 : 1),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: _focused
                      ? Border.all(color: p.focusRing, width: 3)
                      : (_hovered ? Border.all(color: p.lineStrong) : null),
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

enum AvaButtonTone { primary, secondary, quiet, danger }

/// Buttons. Primary = Ion fill (human action). Secondary = hairline-framed
/// control. Quiet = text with a hairline underline. Danger = framed in the
/// danger tone, for destructive actions. [large] gives the 56dp hero size.
class AvaButton extends StatelessWidget {
  const AvaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = AvaButtonTone.primary,
    this.glyph,
    this.busy = false,
    this.expand = false,
    this.large = false,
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
       busy = false,
       large = false;

  const AvaButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.expand = false,
    this.large = false,
    this.busy = false,
    this.semanticHint,
  }) : tone = AvaButtonTone.secondary;

  final String label;
  final VoidCallback? onPressed;
  final AvaButtonTone tone;
  final AvaGlyphKind? glyph;
  final bool busy;
  final bool expand;
  final bool large;
  final String? semanticHint;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final enabled = onPressed != null && !busy;
    final framed = tone != AvaButtonTone.quiet;
    final fg = switch (tone) {
      AvaButtonTone.primary => p.onIon,
      AvaButtonTone.secondary => p.textPrimary,
      AvaButtonTone.quiet => p.textPrimary,
      AvaButtonTone.danger => p.danger,
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (glyph != null) ...[
          AvaGlyph(glyph!, size: 20, color: tone == AvaButtonTone.secondary ? p.ion : fg),
          const SizedBox(width: AvaSpace.s2),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: (large ? ava.text.body : ava.text.label).weight(600).copyWith(color: fg),
          ),
        ),
        if (busy) ...[const SizedBox(width: AvaSpace.s3), _DetentTicks(color: fg)],
      ],
    );
    final minH = large ? 56.0 : AvaLayout.touchMinTarget;
    return AvaPressable(
      onTap: enabled ? onPressed : null,
      semanticLabel: label,
      semanticHint: semanticHint,
      excludeChildSemantics: true,
      minSize: Size(AvaLayout.touchMinTarget, minH),
      child: framed
          ? Container(
              constraints: BoxConstraints(minHeight: minH),
              padding: EdgeInsetsDirectional.symmetric(horizontal: large ? AvaSpace.s5 : AvaSpace.s4, vertical: AvaSpace.s2),
              decoration: BoxDecoration(
                color: switch (tone) {
                  AvaButtonTone.primary => p.ion,
                  AvaButtonTone.danger => p.dangerSubtle,
                  _ => p.raised,
                },
                borderRadius: BorderRadius.circular(AvaRadius.control),
                border: switch (tone) {
                  AvaButtonTone.primary => null,
                  AvaButtonTone.danger => Border.all(color: p.danger),
                  _ => Border.all(color: p.lineStrong),
                },
              ),
              child: Center(widthFactor: expand ? null : 1, child: content),
            )
          : Container(
              constraints: BoxConstraints(minHeight: minH),
              padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: AvaSpace.s2),
              alignment: AlignmentDirectional.center,
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.lineStrong))),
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

/// Segmented selector on a sunken track; the selected option is raised with
/// an Ion frame and a check, so selection never relies on colour alone.
/// Wraps under large text scales instead of overflowing.
class AvaSegmented<T> extends StatelessWidget {
  const AvaSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.semanticLabel,
    this.expand = false,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;
  final String semanticLabel;

  /// Options share the full width equally (when they fit on one line).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    Widget option(T v, String label) {
      final selected = v == value;
      return AvaPressable(
        key: ValueKey('seg-$v'),
        onTap: onChanged == null ? null : () => onChanged!(v),
        semanticLabel: label,
        selected: selected,
        excludeChildSemantics: true,
        radius: AvaRadius.control - 2,
        minSize: const Size(AvaLayout.touchMinTargetDense, AvaLayout.touchMinTargetDense),
        child: AnimatedContainer(
          duration: context.motion(AvaDurations.quick),
          curve: AvaCurves.standard,
          constraints: const BoxConstraints(minHeight: AvaLayout.touchMinTargetDense),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3, vertical: AvaSpace.s2),
          decoration: BoxDecoration(
            color: selected ? p.raised : null,
            borderRadius: BorderRadius.circular(AvaRadius.control - 2),
            border: Border.all(color: selected ? p.ion : const Color(0x00000000), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[AvaGlyph(AvaGlyphKind.check, size: 16, color: p.ion), const SizedBox(width: AvaSpace.s1)],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: ava.text.label.weight(selected ? 600 : 500).copyWith(color: selected ? p.textPrimary : p.textSecondary),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: semanticLabel,
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.all(3),
        decoration: BoxDecoration(
          color: p.sunken,
          borderRadius: BorderRadius.circular(AvaRadius.control),
          border: Border.all(color: p.hairline),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            if (expand && scale <= 1.3 && c.maxWidth.isFinite) {
              return Row(children: [for (final (v, l) in options) Expanded(child: option(v, l))]);
            }
            return Wrap(spacing: 2, runSpacing: 2, children: [for (final (v, l) in options) option(v, l)]);
          },
        ),
      ),
    );
  }
}

/// A filter chip: hairline frame; selected = Ion frame, subtle Ion fill and
/// a check glyph (never colour alone).
class AvaChip extends StatelessWidget {
  const AvaChip({super.key, required this.label, required this.selected, required this.onTap, this.glyph});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final AvaGlyphKind? glyph;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return AvaPressable(
      onTap: onTap,
      semanticLabel: label,
      selected: selected,
      excludeChildSemantics: true,
      radius: AvaRadius.round,
      minSize: const Size(AvaLayout.touchMinTarget, AvaLayout.touchMinTarget),
      child: Center(
        widthFactor: 1,
        child: AnimatedContainer(
          duration: context.motion(AvaDurations.quick),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s4, vertical: AvaSpace.s1),
          decoration: BoxDecoration(
            color: selected ? p.ionSubtle : p.surface,
            borderRadius: BorderRadius.circular(AvaRadius.round),
            border: Border.all(color: selected ? p.ion : p.lineStrong.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected)
                AvaGlyph(AvaGlyphKind.check, size: 16, color: p.ion)
              else if (glyph != null)
                AvaGlyph(glyph!, size: 16, color: p.textSecondary),
              if (selected || glyph != null) const SizedBox(width: AvaSpace.s2),
              Flexible(
                child: Text(label, style: ava.text.label.copyWith(color: selected ? p.textPrimary : p.textSecondary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A grouping surface: raised neutral, hairline frame, 16–24 radius. Used
/// only where it organises information (settings groups, cards, notices).
class AvaPanel extends StatelessWidget {
  const AvaPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(AvaSpace.s4),
    this.radius = AvaRadius.card,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.hairline),
      ),
      child: child,
    );
  }
}

enum MessageTone { info, success, warning, danger }

/// An inline message (field-level or form-level): tinted panel + glyph +
/// text. Announced as a live region.
class AvaMessage extends StatelessWidget {
  const AvaMessage({super.key, required this.tone, required this.text, this.title, this.action});
  final MessageTone tone;
  final String text;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final (bg, fg, glyph) = switch (tone) {
      MessageTone.info => (p.ionSubtle, p.ion, AvaGlyphKind.info),
      MessageTone.success => (p.successSubtle, p.success, AvaGlyphKind.check),
      MessageTone.warning => (p.warningSubtle, p.warning, AvaGlyphKind.info),
      MessageTone.danger => (p.dangerSubtle, p.danger, AvaGlyphKind.info),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s3, AvaSpace.s4, AvaSpace.s3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AvaRadius.control),
          border: Border.all(color: fg.withValues(alpha: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvaGlyph(glyph, size: 20, color: fg),
            const SizedBox(width: AvaSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(title!, style: ava.text.label.weight(600).copyWith(color: p.textPrimary)),
                    const SizedBox(height: 2),
                  ],
                  Text(text, style: ava.text.small.copyWith(color: p.textPrimary)),
                  if (action != null) ...[const SizedBox(height: AvaSpace.s2), action!],
                ],
              ),
            ),
          ],
        ),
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

/// Form field: a readable label above a framed input (16 sp+), helper or
/// error text below. Focus = Ion 2px frame; error = danger frame + message.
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
    this.helper,
    this.textDirection,
    this.enabled = true,
    this.fieldKey,
    this.autocorrect = true,
    this.focusNode,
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
  final String? helper;
  final TextDirection? textDirection;
  final bool enabled;
  final Key? fieldKey;
  final bool autocorrect;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AvaRadius.control),
      borderSide: BorderSide(color: c, width: w),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s2),
            child: Text(label, style: ava.text.label.weight(600).copyWith(color: p.textPrimary)),
          ),
        ),
        Semantics(
          label: label,
          child: TextFormField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            keyboardType: keyboardType,
            obscureText: obscure,
            autocorrect: autocorrect && !obscure,
            enableSuggestions: !obscure,
            validator: validator,
            autofillHints: autofillHints,
            textInputAction: textInputAction,
            onFieldSubmitted: onSubmitted,
            textDirection: textDirection,
            style: ava.text.bodyL,
            cursorWidth: 2,
            decoration: InputDecoration(
              isDense: false,
              filled: true,
              fillColor: enabled ? p.raised : p.sunken,
              hintText: hint,
              helperText: helper,
              helperMaxLines: 3,
              errorMaxLines: 3,
              helperStyle: ava.text.small.copyWith(color: p.textSecondary),
              errorStyle: ava.text.small.copyWith(color: p.danger),
              contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s4, vertical: 14),
              suffixIcon: suffix,
              suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              border: border(p.lineStrong),
              enabledBorder: border(p.lineStrong.withValues(alpha: 0.7)),
              disabledBorder: border(p.hairline),
              focusedBorder: border(p.ion, 2),
              errorBorder: border(p.danger, 1.5),
              focusedErrorBorder: border(p.danger, 2),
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
                    borderRadius: BorderRadius.circular(AvaRadius.panel),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(header: true, child: Text(title, style: ava.text.title)),
                        const SizedBox(height: AvaSpace.s3),
                        Text(body, style: ava.text.body.copyWith(color: p.textSecondary)),
                        const SizedBox(height: AvaSpace.s5),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: AvaSpace.s4,
                          runSpacing: AvaSpace.s2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            AvaButton.secondary(label: cancel, onPressed: () => Navigator.of(context).pop(false)),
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
        borderRadius: BorderRadius.circular(AvaRadius.control),
        side: BorderSide(color: ava.palette.lineStrong),
      ),
      content: Text(message, style: ava.text.body.copyWith(color: ava.palette.textPrimary)),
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
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AvaRadius.sheet)),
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
                padding: const EdgeInsetsDirectional.only(top: AvaSpace.s3, bottom: AvaSpace.s1),
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: p.lineStrong, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
              Flexible(child: builder(context)),
            ],
          ),
        ),
      );
    },
  );
}
