import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/annotations.dart';
import '../../core/widgets/exploded_view.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models/models.dart';
import '../settings/settings_controller.dart';
import 'speech_service.dart';

String kindLabel(AppLocalizations l, AnalysisKind k) => switch (k) {
  AnalysisKind.describe => l.kindDescribe,
  AnalysisKind.ocr => l.kindOcr,
  AnalysisKind.document => l.kindDocument,
};

String kindTitle(AppLocalizations l, AnalysisKind k) => switch (k) {
  AnalysisKind.describe => l.kindDescribeTitle,
  AnalysisKind.ocr => l.kindOcrTitle,
  AnalysisKind.document => l.kindDocumentTitle,
};

/// A completed analysis printed as an atlas plate.
class PlateView extends ConsumerStatefulWidget {
  const PlateView({
    super.key,
    required this.analysis,
    required this.plateNumber,
    required this.sequence,
    required this.selectedId,
    required this.onSelect,
    required this.image,
    required this.aspectRatio,
    this.onRerun,
  });

  final VoidCallback? onRerun;

  final Analysis analysis;
  final int plateNumber;
  final int sequence;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final Widget image;
  final double aspectRatio;

  @override
  ConsumerState<PlateView> createState() => _PlateViewState();
}

class _PlateViewState extends ConsumerState<PlateView> {
  bool _exploded = false;

  AnalysisResult get _r => widget.analysis.result!;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _r.readableText));
    if (mounted) showAvaToast(context, context.l10n.toolCopied);
  }

  Future<void> _share() async {
    final l = context.l10n;
    final header = '${l.plateNumber(formatPlateNumber(widget.plateNumber))} — ${kindTitle(l, widget.analysis.kind)}';
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: '$header\n\n${_r.readableText}',
        subject: header,
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _speak(SpeechService speech) async {
    if (speech.speaking.value) return speech.stop();
    final ok = await speech.speak(
      _r.readableText,
      language: widget.analysis.language,
      rate: ref.read(settingsProvider).speechRate,
    );
    if (!ok && mounted) showAvaToast(context, context.l10n.speechUnavailable);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final a = widget.analysis;
    final r = _r;
    final lang = a.language.wire;
    // Sections are numbered in the order they are rendered (absent ones leave no gap).
    var section = 0;
    String nextSection() => '§${++section}';
    final type = ava.forContent(lang);
    final dir = directionFor(lang);
    final speech = ref.watch(speechServiceProvider);
    final perception = perceptionAnnotations(r);
    final text = textAnnotations(r);
    final hasReadable = r.readableText.trim().isNotEmpty;

    final sections = <Widget>[
      PlateHeader(
        plateNumber: widget.plateNumber,
        sequence: widget.sequence,
        kindLabel: kindLabel(l, a.kind),
        title: kindTitle(l, a.kind),
        date: a.completedAt ?? a.createdAt,
        provider: a.provider,
        duration: a.durationMs == null ? null : Duration(milliseconds: a.durationMs!),
      ),
      const SizedBox(height: AvaSpace.s5),
      if (r.summary != null && r.summary!.trim().isNotEmpty)
        Text(r.summary!, textDirection: dir, style: type.bodyL)
      else if (a.kind == AnalysisKind.describe)
        Text(l.summaryNone, style: ava.text.bodyL.copyWith(color: p.textTertiary)),
      if (r.objects.isNotEmpty) ...[
        const SizedBox(height: AvaSpace.s6),
        SectionLabel(l.sectionAnnotations, index: nextSection()),
        const SizedBox(height: AvaSpace.s2),
        AnnotationList(
          annotations: perception,
          selectedId: widget.selectedId,
          onSelect: widget.onSelect,
          contentLanguage: lang,
        ),
      ],
      if (!r.hasRegions && (r.objects.isNotEmpty || r.textBlocks.isNotEmpty)) ...[
        const SizedBox(height: AvaSpace.s3),
        Text(
          l.regionsNone,
          key: const ValueKey('regions-none'),
          style: ava.text.data.copyWith(color: p.textTertiary),
        ),
      ],
      if (r.textBlocks.isNotEmpty || (r.fullText?.isNotEmpty ?? false)) ...[
        const SizedBox(height: AvaSpace.s6),
        SectionLabel(
          l.sectionText,
          index: nextSection(),
          trailing: Text(
            [
              l.textLines(r.textBlocks.length),
              if (r.quality.ocrMeanConfidence != null) l.meanConfidence(formatConfidence(r.quality.ocrMeanConfidence)),
            ].join(' · '),
            style: ava.text.data,
          ),
        ),
        const SizedBox(height: AvaSpace.s2),
        if (r.textBlocks.isEmpty)
          SelectableText(r.fullText!, textDirection: dir, style: type.body)
        else
          for (final (i, b) in r.textBlocks.indexed)
            _TextLine(
              block: b,
              annotation: text[i],
              selected: widget.selectedId == text[i].id,
              onSelect: widget.onSelect,
            ),
      ],
      if (r.document != null) ...[
        const SizedBox(height: AvaSpace.s6),
        SectionLabel(
          l.sectionDocument,
          index: nextSection(),
          trailing: r.document!.docType == null ? null : Text(r.document!.docType!.toUpperCase(), style: ava.text.data),
        ),
        for (final f in r.document!.fields) _FieldRow(field: f, language: lang),
      ],
      if (r.tags.isNotEmpty) ...[
        const SizedBox(height: AvaSpace.s4),
        Text(r.tags.map((t) => '#$t').join('   '), style: ava.text.data.copyWith(color: p.lumen)),
      ],
      const SizedBox(height: AvaSpace.s6),
      SectionLabel(l.sectionMeasurements, index: nextSection()),
      const SizedBox(height: AvaSpace.s3),
      _Measurements(m: r.measurements),
      if (_limitations(l, r).isNotEmpty) ...[
        const SizedBox(height: AvaSpace.s6),
        SectionLabel(l.sectionWarnings, index: nextSection()),
        const SizedBox(height: AvaSpace.s2),
        for (final w in _limitations(l, r))
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 7, end: AvaSpace.s3),
                  child: Container(width: 6, height: 6, color: p.warning),
                ),
                Expanded(
                  child: Text(w, style: ava.text.small.copyWith(color: p.textPrimary)),
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: AvaSpace.s5),
      const SizedBox(height: AvaSpace.s2),
      ValueListenableBuilder<bool>(
        valueListenable: speech.speaking,
        builder: (context, speaking, _) => ToolRail(
          tools: [
            RailTool(AvaGlyphKind.copy, l.toolCopy, hasReadable ? _copy : null),
            RailTool(AvaGlyphKind.share, l.toolShare, hasReadable ? _share : null),
            RailTool(
              speaking ? AvaGlyphKind.stop : AvaGlyphKind.speak,
              speaking ? l.toolStop : l.toolListen,
              hasReadable ? () => _speak(speech) : null,
              active: speaking,
            ),
            RailTool(
              AvaGlyphKind.layers,
              _exploded ? l.toolCollapseShort : l.toolExplodeShort,
              () => setState(() => _exploded = !_exploded),
              active: _exploded,
              semanticLabel: _exploded ? l.toolCollapse : l.toolExplode,
            ),
            RailTool(AvaGlyphKind.retry, l.rerun, widget.onRerun),
          ],
        ),
      ),
      AnimatedSize(
        duration: context.motion(AvaDurations.deliberate),
        curve: AvaCurves.settle,
        alignment: AlignmentDirectional.topStart,
        child: _exploded
            ? Padding(
                padding: const EdgeInsetsDirectional.only(top: AvaSpace.s3),
                child: ExplodedView(
                  image: widget.image,
                  aspectRatio: widget.aspectRatio,
                  perception: perception,
                  text: text,
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: sections);
  }

  List<String> _limitations(AppLocalizations l, AnalysisResult r) => [
    ...r.warnings,
    if (r.quality.lowLight) l.qualityLowLight,
    if (r.quality.blurry) l.qualityBlurry,
    if (r.quality.lowResolution) l.qualityLowRes,
    ...r.quality.notes,
  ];
}

class _TextLine extends StatelessWidget {
  const _TextLine({required this.block, required this.annotation, required this.selected, required this.onSelect});
  final TextBlock block;
  final PlateAnnotation annotation;
  final bool selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final lang = block.language == 'ar' || block.language == 'en' ? block.language! : detectLanguage(block.text);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: annotation.located ? () => onSelect(selected ? null : annotation.id) : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2),
        decoration: BoxDecoration(
          color: selected ? p.lumen.withValues(alpha: 0.08) : null,
          border: Border(bottom: BorderSide(color: p.hairline)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 36,
              child: Text(
                (block.lineIndex + 1).toString().padLeft(2, '0'),
                style: ava.text.data.copyWith(color: annotation.located ? p.lumen : p.textTertiary),
              ),
            ),
            Expanded(
              child: SelectableText(block.text, textDirection: directionFor(lang), style: ava.forContent(lang).body),
            ),
            const SizedBox(width: AvaSpace.s3),
            _ConfidenceTick(value: block.confidence),
          ],
        ),
      ),
    );
  }
}

/// Confidence as a short hairline gauge + mono value.
class _ConfidenceTick extends StatelessWidget {
  const _ConfidenceTick({required this.value});
  final double? value;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(formatConfidence(value), textDirection: TextDirection.ltr, style: ava.text.data),
        const SizedBox(height: 3),
        SizedBox(
          width: 32,
          height: 2,
          child: Stack(
            children: [
              Container(color: p.hairline),
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: (value ?? 0).clamp(0, 1),
                child: Container(color: p.lumen),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.field, required this.language});
  final DocumentField field;
  final String language;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final vLang = detectLanguage(field.value);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(ava.text.microCase(field.key), style: ava.text.micro)),
              Text(
                '${field.kind.toUpperCase()}  ${formatConfidence(field.confidence)}',
                style: ava.text.data.copyWith(color: p.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: AvaSpace.s1),
          SelectableText(field.value, textDirection: directionFor(vLang), style: ava.forContent(vLang).bodyL),
        ],
      ),
    );
  }
}

class _Measurements extends StatelessWidget {
  const _Measurements({required this.m});
  final ImageMeasurements m;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final cells = [
      (l.measureBrightness, m.meanBrightness.toStringAsFixed(2)),
      (l.measureContrast, m.contrast.toStringAsFixed(2)),
      (l.measureSharpness, m.sharpness == null ? '—' : m.sharpness!.toStringAsFixed(2)),
      (l.measureAspect, '${m.aspectRatio.toStringAsFixed(2)} · ${m.width}×${m.height}'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          runSpacing: AvaSpace.s3,
          children: [
            for (final (k, v) in cells)
              FractionallySizedBox(
                widthFactor: 0.5,
                child: Semantics(
                  label: '$k $v',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ava.text.microCase(k), style: ava.text.micro.copyWith(color: p.textTertiary)),
                      const SizedBox(height: 2),
                      Text(
                        v,
                        textDirection: TextDirection.ltr,
                        style: ava.text.data.copyWith(color: p.textPrimary, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (m.dominantColors.isNotEmpty) ...[
          const SizedBox(height: AvaSpace.s4),
          Text(ava.text.microCase(l.measureColors), style: ava.text.micro.copyWith(color: p.textTertiary)),
          const SizedBox(height: AvaSpace.s2),
          Semantics(
            label:
                '${l.measureColors}: ${m.dominantColors.map((c) => '${c.hex} ${(c.ratio * 100).round()}%').join(', ')}',
            excludeSemantics: true,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 14,
                    decoration: BoxDecoration(border: Border.all(color: p.hairline)),
                    child: Row(
                      children: [
                        for (final c in m.dominantColors)
                          Expanded(
                            flex: (c.ratio * 1000).round().clamp(1, 1000),
                            child: Container(color: _hex(c.hex)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AvaSpace.s1),
                  Wrap(
                    spacing: AvaSpace.s3,
                    children: [
                      for (final c in m.dominantColors)
                        Text('${c.hex.toUpperCase()} ${(c.ratio * 100).round()}%', style: ava.text.data),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  static Color _hex(String hex) {
    final h = hex.replaceAll('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16) ?? 0xFF808080;
    return Color(v);
  }
}
