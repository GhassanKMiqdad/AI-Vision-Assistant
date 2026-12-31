import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../l10n/l10n.dart';
import '../motion/motion.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';

enum AnnotationLayer { perception, text }

/// One numbered finding. [box] is only set when the model returned a usable
/// location — findings without coordinates are listed, never drawn.
class PlateAnnotation {
  const PlateAnnotation({
    required this.id,
    required this.number,
    required this.label,
    required this.layer,
    this.confidence,
    this.box,
  });

  final String id;
  final int number;
  final String label;
  final AnnotationLayer layer;
  final double? confidence;
  final Box? box;

  bool get located => box != null;
}

List<PlateAnnotation> perceptionAnnotations(AnalysisResult r) => [
  for (var i = 0; i < r.objects.length; i++)
    PlateAnnotation(
      id: 'o$i',
      number: i + 1,
      label: r.objects[i].label,
      layer: AnnotationLayer.perception,
      confidence: r.objects[i].confidence,
      box: (r.objects[i].box?.isValid ?? false) ? r.objects[i].box : null,
    ),
];

List<PlateAnnotation> textAnnotations(AnalysisResult r) => [
  for (var i = 0; i < r.textBlocks.length; i++)
    PlateAnnotation(
      id: 't$i',
      number: r.textBlocks[i].lineIndex + 1,
      label: r.textBlocks[i].text,
      layer: AnnotationLayer.text,
      confidence: r.textBlocks[i].confidence,
      box: (r.textBlocks[i].box?.isValid ?? false) ? r.textBlocks[i].box : null,
    ),
];

String formatConfidence(double? c) => c == null ? '—' : c.clamp(0, 1).toStringAsFixed(2);

/// Lays an image out at its true aspect ratio so overlays can use normalised
/// coordinates exactly. Images never mirror in RTL.
class FramedImage extends StatelessWidget {
  const FramedImage({super.key, required this.aspectRatio, required this.image, this.overlay});

  final double aspectRatio;
  final Widget image;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio <= 0 ? 1 : aspectRatio,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(fit: StackFit.expand, children: [image, ?overlay]),
        ),
      ),
    );
  }
}

/// Draws returned regions in Lumen (machine perception) and links them to the
/// annotation list: tap a region to select its annotation and vice versa.
class RegionOverlay extends StatelessWidget {
  const RegionOverlay({super.key, required this.annotations, required this.selectedId, required this.onSelect});

  final List<PlateAnnotation> annotations;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final located = annotations.where((a) => a.located).toList();
    if (located.isEmpty) return const SizedBox.shrink(key: ValueKey('region-overlay-empty'));
    final ava = AvaTheme.of(context);
    final l = context.l10n;
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        return GestureDetector(
          key: const ValueKey('region-overlay'),
          behavior: HitTestBehavior.translucent,
          onTapUp: (d) {
            final hit = _hit(located, d.localPosition, size);
            onSelect(hit == null || hit.id == selectedId ? null : hit.id);
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: context.motion(AvaDurations.deliberate),
            curve: AvaCurves.focus,
            builder: (context, ink, _) => CustomPaint(
              size: size,
              painter: _RegionPainter(
                regions: located,
                selectedId: selectedId,
                lumen: ava.palette.lumen,
                onLumen: ava.palette.canvas,
                ink: ink,
                tagStyle: ava.text.data.copyWith(fontSize: 10, height: 1),
                semanticLabel: (a) => l.annotationSemantics(a.number, a.label),
                onSelect: onSelect,
              ),
            ),
          ),
        );
      },
    );
  }

  static PlateAnnotation? _hit(List<PlateAnnotation> regions, Offset p, Size size) {
    PlateAnnotation? best;
    double bestArea = double.infinity;
    for (final a in regions) {
      final r = _rect(a.box!, size).inflate(6);
      if (r.contains(p)) {
        final area = r.width * r.height;
        if (area < bestArea) {
          best = a;
          bestArea = area;
        }
      }
    }
    return best;
  }
}

Rect _rect(Box b, Size s) => Rect.fromLTWH(b.x * s.width, b.y * s.height, b.w * s.width, b.h * s.height);

class _RegionPainter extends CustomPainter {
  _RegionPainter({
    required this.regions,
    required this.selectedId,
    required this.lumen,
    required this.onLumen,
    required this.ink,
    required this.tagStyle,
    required this.semanticLabel,
    required this.onSelect,
  });

  final List<PlateAnnotation> regions;
  final String? selectedId;
  final Color lumen;
  final Color onLumen;

  /// 0→1 "ink" draw-on of the region strokes.
  final double ink;
  final TextStyle tagStyle;
  final String Function(PlateAnnotation) semanticLabel;
  final ValueChanged<String?> onSelect;

  @override
  void paint(Canvas canvas, Size size) {
    for (final a in regions) {
      final selected = a.id == selectedId;
      final dim = selectedId != null && !selected;
      final r = _rect(a.box!, size);
      final color = lumen.withValues(alpha: dim ? 0.35 : 1);
      if (selected) {
        canvas.drawRect(r, Paint()..color = lumen.withValues(alpha: 0.14));
      }
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : 1;
      // Ink: the frame draws from the tag corner around the box.
      final path = Path()..addRect(r);
      for (final metric in path.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * ink), stroke);
      }
      // Corner ticks just outside the box — instrument, not highlighter.
      final t = math.min(8.0, r.shortestSide / 3);
      final tick = Paint()
        ..color = color
        ..strokeWidth = selected ? 2 : 1.25;
      for (final (corner, dx, dy) in [
        (r.topLeft, -1.0, -1.0),
        (r.topRight, 1.0, -1.0),
        (r.bottomLeft, -1.0, 1.0),
        (r.bottomRight, 1.0, 1.0),
      ]) {
        canvas.drawLine(corner + Offset(dx * 2, dy * 2), corner + Offset(dx * 2 + dx * t * 0.5, dy * 2), tick);
        canvas.drawLine(corner + Offset(dx * 2, dy * 2), corner + Offset(dx * 2, dy * 2 + dy * t * 0.5), tick);
      }
      // Number tag.
      final tp = TextPainter(
        text: TextSpan(
          text: '${a.layer == AnnotationLayer.text ? 'T' : ''}${a.number}',
          style: tagStyle.copyWith(color: onLumen),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tag = Rect.fromLTWH(r.left, r.top - tp.height - 6, tp.width + 8, tp.height + 6);
      final placed = tag.top < 0 ? tag.shift(Offset(0, tp.height + 6)) : tag;
      canvas.drawRect(placed, Paint()..color = color);
      tp.paint(canvas, placed.topLeft + const Offset(4, 3));
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final a in regions)
          CustomPainterSemantics(
            rect: _rect(a.box!, size),
            properties: SemanticsProperties(
              label: semanticLabel(a),
              selected: a.id == selectedId,
              button: true,
              textDirection: TextDirection.ltr,
              onTap: () => onSelect(a.id == selectedId ? null : a.id),
            ),
          ),
      ];

  @override
  bool shouldRebuildSemantics(_RegionPainter old) => old.regions != regions || old.selectedId != selectedId;

  @override
  bool shouldRepaint(_RegionPainter old) =>
      old.regions != regions || old.selectedId != selectedId || old.ink != ink || old.lumen != lumen;
}

/// Numbered annotations ①②③. Located findings get a Lumen marker and link to
/// their region; unlocated ones are numbered but marked "not located".
class AnnotationList extends StatelessWidget {
  const AnnotationList({
    super.key,
    required this.annotations,
    required this.selectedId,
    required this.onSelect,
    this.contentLanguage,
  });

  final List<PlateAnnotation> annotations;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final String? contentLanguage;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final l = context.l10n;
    final type = ava.forContent(contentLanguage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in annotations)
          Semantics(
            button: a.located,
            selected: a.id == selectedId,
            label: l.annotationSemantics(a.number, a.label),
            value: a.confidence == null ? null : formatConfidence(a.confidence),
            hint: a.located ? null : l.notLocated,
            onTap: a.located ? () => onSelect(a.id == selectedId ? null : a.id) : null,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: a.located ? () => onSelect(a.id == selectedId ? null : a.id) : null,
              child: AnimatedContainer(
                duration: context.motion(AvaDurations.quick),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2),
                decoration: BoxDecoration(
                  color: a.id == selectedId ? p.lumen.withValues(alpha: 0.08) : null,
                  border: Border(bottom: BorderSide(color: p.hairline)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _Marker(number: a.number, located: a.located, selected: a.id == selectedId),
                    const SizedBox(width: AvaSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.label, style: type.bodyL),
                          if (!a.located)
                            Text(
                              ava.text.microCase(l.notLocated),
                              style: ava.text.micro.copyWith(color: p.textSecondary, fontSize: 13),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AvaSpace.s3),
                    Text(formatConfidence(a.confidence), style: ava.text.data),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({required this.number, required this.located, required this.selected});
  final int number;
  final bool located;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final color = located ? p.lumen : p.textTertiary;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? color : null,
        border: Border.all(color: color, width: located ? 1.25 : 1),
      ),
      child: Text(
        '$number',
        style: ava.text.data.copyWith(color: selected ? p.canvas : color, fontSize: 13, height: 1),
      ),
    );
  }
}
