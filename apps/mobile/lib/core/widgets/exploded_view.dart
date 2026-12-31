import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';
import 'annotations.dart';
import 'primitives.dart';

enum ExplodedLayer { source, perception, text }

/// Exploded View: the analysed image separated into Source / Perception /
/// Text, tilted in perspective with `Matrix4`. Its purpose is transparency —
/// the user sees exactly what was detected, apart from the photo.
///
/// Drag to tilt; tap a layer (or its label) to isolate it. Reduced motion
/// replaces the stack with a flat layer toggle.
class ExplodedView extends StatefulWidget {
  const ExplodedView({
    super.key,
    required this.image,
    required this.aspectRatio,
    required this.perception,
    required this.text,
  });

  final Widget image;
  final double aspectRatio;
  final List<PlateAnnotation> perception;
  final List<PlateAnnotation> text;

  @override
  State<ExplodedView> createState() => _ExplodedViewState();
}

class _ExplodedViewState extends State<ExplodedView> {
  double _tiltX = 0.95;
  double _tiltZ = -0.55;
  ExplodedLayer? _isolated;
  ExplodedLayer _flat = ExplodedLayer.source;

  String _name(AppLocalizations l, ExplodedLayer layer) => switch (layer) {
    ExplodedLayer.source => l.layerSource,
    ExplodedLayer.perception => l.layerPerception,
    ExplodedLayer.text => l.layerText,
  };

  int _count(ExplodedLayer layer) => switch (layer) {
    ExplodedLayer.source => 1,
    ExplodedLayer.perception => widget.perception.where((a) => a.located).length,
    ExplodedLayer.text => widget.text.where((a) => a.located).length,
  };

  void _toggle(ExplodedLayer layer) => setState(() => _isolated = _isolated == layer ? null : layer);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final reduced = context.reduceMotion;

    final chips = AvaSegmented<ExplodedLayer?>(
      semanticLabel: l.toolExplode,
      value: reduced ? _flat : _isolated,
      options: [if (!reduced) (null, l.layerAll), for (final layer in ExplodedLayer.values) (layer, _name(l, layer))],
      onChanged: (v) => setState(() {
        if (reduced) {
          _flat = v ?? ExplodedLayer.source;
        } else {
          _isolated = v;
        }
      }),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.explodedHint, style: ava.text.small),
        const SizedBox(height: AvaSpace.s3),
        if (reduced) _flatView(context) else _stack(context),
        const SizedBox(height: AvaSpace.s3),
        chips,
      ],
    );
  }

  Widget _layerContent(BuildContext context, ExplodedLayer layer, {required bool framed}) {
    final p = AvaTheme.of(context).palette;
    final content = switch (layer) {
      ExplodedLayer.source => widget.image,
      ExplodedLayer.perception => _Regions(annotations: widget.perception),
      ExplodedLayer.text => _Regions(annotations: widget.text),
    };
    return Container(
      decoration: BoxDecoration(
        color: layer == ExplodedLayer.source ? p.sunken : p.canvas.withValues(alpha: 0.35),
        border: Border.all(color: layer == ExplodedLayer.source ? p.lineStrong : p.lumen.withValues(alpha: 0.6)),
      ),
      child: ClipRect(child: content),
    );
  }

  Widget _flatView(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: widget.aspectRatio,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              fit: StackFit.expand,
              children: [widget.image, if (_flat != ExplodedLayer.source) _layerContent(context, _flat, framed: true)],
            ),
          ),
        ),
        const SizedBox(height: AvaSpace.s2),
        Text('${_name(l, _flat)} · ${l.layerCount(_count(_flat))}', style: ava.text.data),
      ],
    );
  }

  Widget _stack(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final layerW = w * 0.62;
        final layerH = layerW / (widget.aspectRatio <= 0 ? 1 : widget.aspectRatio);
        final spacing = math.min(110.0, layerH * 0.62);
        final height = math.min(440.0, layerH * 0.55 + spacing * 2 + 80);

        Widget layer(ExplodedLayer layer, int i) {
          final dy = (1 - i) * spacing;
          final m = Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..translateByDouble(0, dy, 0, 1)
            ..rotateX(_tiltX)
            ..rotateZ(_tiltZ);
          final dim = _isolated != null && _isolated != layer;
          return Positioned.fill(
            child: Center(
              child: Transform(
                alignment: Alignment.center,
                transform: m,
                child: AnimatedOpacity(
                  duration: context.motion(AvaDurations.base),
                  curve: AvaCurves.standard,
                  opacity: dim ? 0.1 : 1,
                  child: GestureDetector(
                    onTap: () => _toggle(layer),
                    child: SizedBox(
                      width: layerW,
                      height: layerH,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: _layerContent(context, layer, framed: false),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        Widget label(ExplodedLayer layer, int i) {
          final dy = (1 - i) * spacing * 0.62;
          final active = _isolated == null || _isolated == layer;
          return PositionedDirectional(
            end: 0,
            top: height / 2 + dy - 18,
            child: AvaPressable(
              onTap: () => _toggle(layer),
              semanticLabel: '${_name(l, layer)}, ${l.layerCount(_count(layer))}',
              selected: _isolated == layer,
              excludeChildSemantics: true,
              minSize: const Size(48, 36),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 18, height: 1, color: active ? p.lineStrong : p.hairline),
                  const SizedBox(width: AvaSpace.s2),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(i + 1).toString().padLeft(2, '0')}  ${ava.text.microCase(_name(l, layer))}',
                        style: ava.text.micro.copyWith(color: active ? p.textPrimary : p.textTertiary),
                      ),
                      if (layer != ExplodedLayer.source)
                        Text(
                          l.layerCount(_count(layer)),
                          style: ava.text.data.copyWith(
                            color: layer == ExplodedLayer.source ? p.textTertiary : p.lumen,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        return GestureDetector(
          onPanUpdate: (d) => setState(() {
            _tiltX = (_tiltX - d.delta.dy * 0.006).clamp(0.25, 1.2);
            _tiltZ = (_tiltZ + d.delta.dx * 0.006).clamp(-1.0, 1.0);
          }),
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (i, l0) in ExplodedLayer.values.indexed) layer(l0, i),
                for (final (i, l0) in ExplodedLayer.values.indexed) label(l0, i),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Regions extends StatelessWidget {
  const _Regions({required this.annotations});
  final List<PlateAnnotation> annotations;

  @override
  Widget build(BuildContext context) {
    final located = annotations.where((a) => a.located).toList();
    if (located.isEmpty) {
      final ava = AvaTheme.of(context);
      return Center(
        child: Text('∅', style: ava.text.displayM.copyWith(color: ava.palette.textTertiary)),
      );
    }
    return ExcludeSemantics(
      child: RegionOverlay(annotations: located, selectedId: null, onSelect: (_) {}),
    );
  }
}
