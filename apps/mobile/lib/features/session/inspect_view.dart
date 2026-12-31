import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/annotations.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/primitives.dart';
import 'session_screen.dart' show PageAspect;

/// Opens the full-screen inspect mode for one page.
Future<void> openInspect(
  BuildContext context, {
  required String title,
  required String? pageLabel,
  required double aspectRatio,
  required String sessionId,
  required int page,
  required Widget image,
  required List<PlateAnnotation> regions,
}) {
  final reduced = context.reduceMotion;
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: reduced ? AvaDurations.reducedMax : AvaDurations.base,
      reverseTransitionDuration: reduced ? AvaDurations.reducedMax : AvaDurations.quick,
      pageBuilder: (context, _, _) => InspectView(
        title: title,
        pageLabel: pageLabel,
        aspectRatio: aspectRatio,
        sessionId: sessionId,
        page: page,
        image: image,
        regions: regions,
      ),
      transitionsBuilder: (context, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

/// Inspect mode: pinch-zoom and pan the source with `InteractiveViewer`.
/// The region overlay is *inside* the transformed child, so boxes stay
/// aligned with the pixels at every zoom level; the image sits in an LTR
/// frame so RTL never mirrors it.
class InspectView extends ConsumerStatefulWidget {
  const InspectView({
    super.key,
    required this.title,
    required this.pageLabel,
    required this.aspectRatio,
    required this.sessionId,
    required this.page,
    required this.image,
    required this.regions,
    this.controller,
  });

  final String title;
  final String? pageLabel;
  final double aspectRatio;
  final String sessionId;
  final int page;
  final Widget image;
  final List<PlateAnnotation> regions;

  /// For tests: drive the zoom directly.
  final TransformationController? controller;

  @override
  ConsumerState<InspectView> createState() => _InspectViewState();
}

class _InspectViewState extends ConsumerState<InspectView> {
  late final TransformationController _t = widget.controller ?? TransformationController();
  String? _selected;
  bool _boxes = true;

  @override
  void dispose() {
    if (widget.controller == null) _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Scaffold(
      key: const ValueKey('inspect-view'),
      backgroundColor: p.sunken,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AvaTopBar(
              leading: GlyphButton(
                key: const ValueKey('inspect-close'),
                glyph: AvaGlyphKind.close,
                label: l.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
              title: Semantics(
                header: true,
                child: Text(
                  [l.inspect, ?widget.pageLabel].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ava.text.body.copyWith(color: p.textPrimary),
                ),
              ),
              actions: [
                if (widget.regions.any((r) => r.located))
                  GlyphButton(
                    key: const ValueKey('inspect-boxes'),
                    glyph: _boxes ? AvaGlyphKind.eye : AvaGlyphKind.eyeOff,
                    label: _boxes ? l.inspectBoxesOn : l.inspectBoxesOff,
                    selected: _boxes,
                    onPressed: () => setState(() => _boxes = !_boxes),
                  ),
                GlyphButton(
                  key: const ValueKey('inspect-reset'),
                  glyph: AvaGlyphKind.retry,
                  label: l.inspectReset,
                  onPressed: () => _t.value = Matrix4.identity(),
                ),
              ],
            ),
            Expanded(
              child: ClipRect(
                child: InteractiveViewer(
                  key: const ValueKey('inspect-viewer'),
                  transformationController: _t,
                  minScale: 1,
                  maxScale: 8,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(AvaSpace.s3),
                      child: PageAspect(
                        sessionId: widget.sessionId,
                        page: widget.page,
                        fallback: widget.aspectRatio,
                        builder: (context, aspect) => FramedImage(
                          key: const ValueKey('inspect-frame'),
                          aspectRatio: aspect,
                          image: widget.image,
                          overlay: _boxes
                              ? RegionOverlay(
                                  annotations: widget.regions,
                                  selectedId: _selected,
                                  onSelect: (id) => setState(() => _selected = id),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s2, AvaSpace.s4, AvaSpace.s3),
              child: Text(l.inspectHint, textAlign: TextAlign.center, style: ava.text.small),
            ),
          ],
        ),
      ),
    );
  }
}
