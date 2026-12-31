import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/ava_typography.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/annotations.dart';
import '../../core/widgets/exploded_view.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models/models.dart';
import '../settings/settings_controller.dart';
import 'export_sheet.dart';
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

/// `1, 2, 3, 5` → `1–3, 5`.
String formatPages(List<int> pages) {
  final sorted = {...pages}.toList()..sort();
  final parts = <String>[];
  var i = 0;
  while (i < sorted.length) {
    var j = i;
    while (j + 1 < sorted.length && sorted[j + 1] == sorted[j] + 1) {
      j++;
    }
    parts.add(i == j ? '${sorted[i]}' : '${sorted[i]}–${sorted[j]}');
    i = j + 1;
  }
  return parts.join(', ');
}

enum PlateSection { summary, text, fields, details }

/// A completed analysis printed as a plate: the header (with the result
/// mode always visible), then Summary · Extracted text · Document fields ·
/// Details. Copy / Listen / Export sit beside the content they act on;
/// provider, model and timing are in Details, on demand.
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
    this.pageCount = 1,
    this.onShowPage,
    this.olderReading = false,
    this.onShowLatest,
  });

  final VoidCallback? onRerun;
  final Analysis analysis;
  final int plateNumber;
  final int sequence;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final Widget image;
  final double aspectRatio;

  /// Pages of the source (documents); 1 for images.
  final int pageCount;

  /// Shows a page on the stage (tapping a text line traces it to its page).
  final ValueChanged<int>? onShowPage;

  /// This is not the latest reading of its kind (opened from a grounding link).
  final bool olderReading;
  final VoidCallback? onShowLatest;

  @override
  ConsumerState<PlateView> createState() => _PlateViewState();
}

class _PlateViewState extends ConsumerState<PlateView> {
  late PlateSection _section = _initial();
  bool _exploded = false;

  AnalysisResult get _r => widget.analysis.result!;

  /// "Read text" opens on the text it was asked for; its summary only counts
  /// lines. With no text found, the summary says so.
  PlateSection _initial() => widget.analysis.kind == AnalysisKind.ocr && _r.textBlocks.isNotEmpty
      ? PlateSection.text
      : PlateSection.summary;

  @override
  void didUpdateWidget(PlateView old) {
    super.didUpdateWidget(old);
    if (old.analysis.id != widget.analysis.id) {
      _section = _initial();
      _exploded = false;
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showAvaToast(context, context.l10n.toolCopied);
  }

  Future<void> _export() async {
    final box = context.findRenderObject() as RenderBox?;
    await showExportSheet(
      context,
      sessionId: widget.analysis.sessionId,
      analysisId: widget.analysis.id,
      origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    );
  }

  Future<void> _listen(String key, String text) async {
    final ok = await toggleSpeech(
      ref,
      key: key,
      text: text,
      language: widget.analysis.language,
      rate: ref.read(settingsProvider).speechRate,
    );
    if (!ok && mounted) showAvaToast(context, context.l10n.speechUnavailable);
  }

  List<PlateSection> get _sections {
    final r = _r;
    final k = widget.analysis.kind;
    return [
      PlateSection.summary,
      if (r.textBlocks.isNotEmpty || (r.fullText?.trim().isNotEmpty ?? false) || k != AnalysisKind.describe)
        PlateSection.text,
      if (r.document != null || k == AnalysisKind.document) PlateSection.fields,
      PlateSection.details,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final a = widget.analysis;
    final sections = _sections;
    final section = sections.contains(_section) ? _section : PlateSection.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(analysis: a, plateNumber: widget.plateNumber, sequence: widget.sequence),
        if (widget.olderReading) ...[
          const SizedBox(height: AvaSpace.s3),
          AvaMessage(
            key: const ValueKey('older-reading'),
            tone: MessageTone.info,
            text: l.olderReading,
            action: widget.onShowLatest == null
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AvaButton.quiet(label: l.showLatest, onPressed: widget.onShowLatest),
                  ),
          ),
        ],
        const SizedBox(height: AvaSpace.s4),
        _SectionTabs(
          sections: sections,
          value: section,
          onChanged: (s) => setState(() => _section = s),
        ),
        const SizedBox(height: AvaSpace.s4),
        AnimatedSwitcher(
          duration: context.motion(AvaDurations.base),
          switchInCurve: AvaCurves.focus,
          layoutBuilder: (current, previous) =>
              Stack(alignment: AlignmentDirectional.topStart, children: [...previous, ?current]),
          child: KeyedSubtree(
            key: ValueKey(section),
            child: switch (section) {
              PlateSection.summary => _summary(context),
              PlateSection.text => _text(context),
              PlateSection.fields => _fields(context),
              PlateSection.details => _details(context),
            },
          ),
        ),
      ],
    );
  }

  Widget _actions(List<Widget> children) => Padding(
    padding: const EdgeInsetsDirectional.only(top: AvaSpace.s4),
    child: Wrap(spacing: AvaSpace.s2, runSpacing: AvaSpace.s2, children: children),
  );

  Widget _summary(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final a = widget.analysis;
    final r = _r;
    final lang = a.language.wire;
    final type = ava.forContent(lang);
    final perception = perceptionAnnotations(r);
    final summary = r.summary?.trim() ?? '';
    final readable = r.readableText.trim();
    final limitations = _limitations(l, r);
    return Column(
      key: const ValueKey('section-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.pageCount > 1) ...[
          ScopeBlock(result: r, pageCount: widget.pageCount, visualUnknown: ScopeBlock.isVisualUnknown(a, r)),
          const SizedBox(height: AvaSpace.s4),
        ],
        if (summary.isNotEmpty)
          SelectableText(summary, textDirection: directionFor(lang), style: type.bodyL)
        else
          Text(
            a.kind == AnalysisKind.describe ? l.summaryNone : l.summaryEmptyOcr,
            style: ava.text.body.copyWith(color: p.textSecondary),
          ),
        _actions([
          _ContentAction(glyph: AvaGlyphKind.copy, label: l.toolCopy, onTap: readable.isEmpty ? null : () => _copy(readable)),
          _ListenAction(speechKey: 'plate-${a.id}', onTap: readable.isEmpty ? null : () => _listen('plate-${a.id}', readable)),
          _ContentAction(glyph: AvaGlyphKind.share, label: l.toolExport, onTap: _export),
        ]),
        if (r.objects.isNotEmpty) ...[
          const SizedBox(height: AvaSpace.s5),
          SectionLabel(l.sectionAnnotations),
          const SizedBox(height: AvaSpace.s1),
          AnnotationList(
            annotations: perception,
            selectedId: widget.selectedId,
            onSelect: (id) {
              if (id != null) widget.onShowPage?.call(1);
              widget.onSelect(id);
            },
            contentLanguage: lang,
          ),
        ],
        if (!r.hasRegions && (r.objects.isNotEmpty || r.textBlocks.isNotEmpty)) ...[
          const SizedBox(height: AvaSpace.s3),
          Text(l.regionsNone, key: const ValueKey('regions-none'), style: ava.text.small),
        ],
        if (r.tags.isNotEmpty) ...[
          const SizedBox(height: AvaSpace.s4),
          Wrap(
            spacing: AvaSpace.s2,
            runSpacing: AvaSpace.s2,
            children: [
              for (final t in r.tags)
                Container(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3, vertical: AvaSpace.s1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AvaRadius.round),
                    border: Border.all(color: p.lumen.withValues(alpha: 0.6)),
                  ),
                  child: Text('#$t', style: ava.forContent(detectLanguage(t)).small.copyWith(color: p.textPrimary)),
                ),
            ],
          ),
        ],
        if (limitations.isNotEmpty) ...[
          const SizedBox(height: AvaSpace.s5),
          SectionLabel(l.sectionWarnings),
          const SizedBox(height: AvaSpace.s2),
          for (final w in limitations)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 2, end: AvaSpace.s3),
                    child: AvaGlyph(AvaGlyphKind.info, size: 18, color: p.warning),
                  ),
                  Expanded(child: Text(w, style: ava.text.body.copyWith(color: p.textPrimary))),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _text(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final r = _r;
    final lang = widget.analysis.language.wire;
    final text = textAnnotations(r);
    final full = (r.fullText?.trim().isNotEmpty ?? false) ? r.fullText!.trim() : r.textBlocks.map((b) => b.text).join('\n');
    final multiPage = widget.pageCount > 1;
    final rows = <Widget>[];
    int? lastPage;
    for (final (i, b) in r.textBlocks.indexed) {
      if (multiPage && b.page != lastPage) {
        lastPage = b.page;
        rows.add(
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AvaSpace.s3),
            child: AvaPressable(
              key: ValueKey('text-page-${b.page}'),
              onTap: widget.onShowPage == null ? null : () => widget.onShowPage!(b.page),
              semanticLabel: l.pageSelect(b.page),
              excludeChildSemantics: true,
              radius: AvaRadius.control,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AvaGlyph(AvaGlyphKind.document, size: 18, color: p.lumen),
                    const SizedBox(width: AvaSpace.s2),
                    Text(l.pageOf(b.page, widget.pageCount), style: ava.text.label.weight(600)),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      rows.add(
        _TextLine(
          block: b,
          annotation: text[i],
          selected: widget.selectedId == text[i].id,
          onSelect: (id) {
            widget.onShowPage?.call(b.page);
            widget.onSelect(id);
          },
        ),
      );
    }
    return Column(
      key: const ValueKey('section-text'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r.textBlocks.isNotEmpty)
          Text(
            [
              l.textLines(r.textBlocks.length),
              if (r.quality.ocrMeanConfidence != null) l.meanConfidence(formatConfidence(r.quality.ocrMeanConfidence)),
            ].join(' · '),
            style: ava.text.small,
          ),
        if (full.isEmpty)
          Text(l.textEmpty, style: ava.text.body.copyWith(color: p.textSecondary))
        else if (r.textBlocks.isEmpty)
          SelectableText(full, textDirection: directionFor(lang), style: ava.forContent(lang).body)
        else
          ...rows,
        if (full.isNotEmpty)
          _actions([
            _ContentAction(glyph: AvaGlyphKind.copy, label: l.copyText, onTap: () => _copy(full)),
            _ListenAction(speechKey: 'text-${widget.analysis.id}', onTap: () => _listen('text-${widget.analysis.id}', full)),
          ]),
      ],
    );
  }

  Widget _fields(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final doc = _r.document;
    final fields = doc?.fields ?? const <DocumentField>[];
    final lang = widget.analysis.language.wire;
    return Column(
      key: const ValueKey('section-fields'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (doc?.docType != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s2),
            child: Text('${l.docType}: ${doc!.docType!}', style: ava.text.label.weight(600)),
          ),
        if (fields.isEmpty)
          Text(l.fieldsEmpty, style: ava.text.body.copyWith(color: p.textSecondary))
        else ...[
          for (final f in fields) _FieldRow(field: f, language: lang),
          _actions([
            _ContentAction(
              glyph: AvaGlyphKind.copy,
              label: l.copyFields,
              onTap: () => _copy(fields.map((f) => '${f.key}: ${f.value}').join('\n')),
            ),
          ]),
        ],
      ],
    );
  }

  Widget _details(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final a = widget.analysis;
    final r = _r;
    final mode = switch (a.provider.mode) {
      ProviderMode.live => l.modeLive,
      ProviderMode.basic => l.modeBasic,
      ProviderMode.demo => l.modeDemo,
      ProviderMode.unavailable => l.capUnavailableTitle,
    };
    final rows = <(String, String)>[
      (l.detailsProvider, a.provider.provider),
      (l.detailsModel, a.provider.model ?? '—'),
      (l.detailsMode, mode),
      if (a.durationMs != null) (l.detailsTime, '${(a.durationMs! / 1000).toStringAsFixed(1)} s'),
      (l.detailsLanguage, a.language == AvaLanguage.ar ? l.langArabic : l.langEnglish),
      (l.detailsWhen, formatStamp(a.completedAt ?? a.createdAt)),
    ];
    return Column(
      key: const ValueKey('section-details'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l.detailsProvenance),
        const SizedBox(height: AvaSpace.s2),
        for (final (k, v) in rows) KeyValueRow(k: k, v: v),
        const SizedBox(height: AvaSpace.s5),
        SectionLabel(l.scopeTitle),
        const SizedBox(height: AvaSpace.s2),
        ScopeBlock(
          result: r,
          pageCount: widget.pageCount,
          framed: false,
          visualUnknown: ScopeBlock.isVisualUnknown(widget.analysis, r),
        ),
        const SizedBox(height: AvaSpace.s5),
        SectionLabel(l.sectionMeasurements),
        const SizedBox(height: AvaSpace.s1),
        Text(l.measurementsNote, style: ava.text.small),
        const SizedBox(height: AvaSpace.s3),
        _Measurements(m: r.measurements),
        const SizedBox(height: AvaSpace.s5),
        Wrap(
          spacing: AvaSpace.s2,
          runSpacing: AvaSpace.s2,
          children: [
            _ContentAction(
              glyph: AvaGlyphKind.layers,
              label: l.layerView,
              active: _exploded,
              semanticLabel: _exploded ? l.toolCollapse : l.toolExplode,
              onTap: () => setState(() => _exploded = !_exploded),
            ),
            _ContentAction(glyph: AvaGlyphKind.retry, label: l.runAgain, onTap: widget.onRerun),
          ],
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
                    perception: perceptionAnnotations(r),
                    text: [
                      for (final t in textAnnotations(r))
                        if (_r.textBlocks[int.parse(t.id.substring(1))].page == 1) t,
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  List<String> _limitations(AppLocalizations l, AnalysisResult r) => [
    ...r.warnings,
    if (r.quality.lowLight) l.qualityLowLight,
    if (r.quality.blurry) l.qualityBlurry,
    if (r.quality.lowResolution) l.qualityLowRes,
    ...r.quality.notes,
  ];
}

/// Plate head: catalogue line, the title, and the result mode — always
/// visible (LIVE with its model, or the BASIC / DEMO stamp).
class _Header extends StatelessWidget {
  const _Header({required this.analysis, required this.plateNumber, required this.sequence});
  final Analysis analysis;
  final int plateNumber;
  final int sequence;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final a = analysis;
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AvaSpace.s3,
            runSpacing: AvaSpace.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${l.plateNumber(formatPlateNumber(plateNumber))} · ${sequence.toString().padLeft(2, '0')}',
                style: ava.text.data.copyWith(color: p.textSecondary),
              ),
              Text(formatStamp(a.completedAt ?? a.createdAt), style: ava.text.data.copyWith(color: p.textSecondary)),
            ],
          ),
          const SizedBox(height: AvaSpace.s2),
          Semantics(header: true, child: Text(kindTitle(l, a.kind), style: ava.text.displayM)),
          const SizedBox(height: AvaSpace.s3),
          ModeBadge(provider: a.provider),
        ],
      ),
    );
  }
}

/// The result mode, always shown: `LIVE · model` framed in the machine-voice
/// colour, or the BASIC / DEMO stamp.
class ModeBadge extends StatelessWidget {
  const ModeBadge({super.key, required this.provider});
  final ProviderRef provider;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    if (provider.mode.needsStamp) return ProvenanceStamp(mode: provider.mode, tilt: false);
    final model = provider.model ?? provider.provider;
    return Semantics(
      label: l.provenanceSemantics(model, l.modeLive),
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey('mode-badge-live'),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3, vertical: AvaSpace.s1),
          decoration: BoxDecoration(
            color: p.iris.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AvaRadius.round),
            border: Border.all(color: p.iris.withValues(alpha: 0.7)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IrisGlyph(size: 14, color: p.iris),
              const SizedBox(width: AvaSpace.s2),
              Flexible(
                child: Text(
                  '${ava.text.microCase(l.modeLive)} · $model',
                  textDirection: TextDirection.ltr,
                  overflow: TextOverflow.ellipsis,
                  style: ava.text.data.copyWith(color: p.textPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a model looked at vs. which pages had their text read (v1.2
/// `visual_pages` / `text_pages`). Never claims sight in basic mode.
class ScopeBlock extends StatelessWidget {
  const ScopeBlock({
    super.key,
    required this.result,
    required this.pageCount,
    this.framed = true,
    this.visualUnknown = false,
  });

  /// A live description stored before `visual_pages` existed: a model did
  /// look, but which pages was not recorded, so nothing is said about it.
  static bool isVisualUnknown(Analysis a, AnalysisResult r) =>
      a.kind == AnalysisKind.describe && a.provider.mode == ProviderMode.live && r.visualPages.isEmpty;

  final bool visualUnknown;
  final AnalysisResult result;
  final int pageCount;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    String pages(List<int> ps) => ps.length == 1 ? l.pageList(formatPages(ps)) : l.pagesList(formatPages(ps));
    final visual = result.visualPages.isEmpty ? l.scopeVisualNone : l.scopeVisual(pages(result.visualPages));
    final text = result.textPages.isEmpty ? l.scopeTextNone : l.scopeText(pages(result.textPages));
    Widget line(AvaGlyphKind g, String s, Color c, Key key) => Padding(
      key: key,
      padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsetsDirectional.only(top: 2), child: AvaGlyph(g, size: 18, color: c)),
          const SizedBox(width: AvaSpace.s2),
          Expanded(child: Text(s, style: ava.text.small.copyWith(color: p.textPrimary))),
        ],
      ),
    );
    final body = Column(
      key: const ValueKey('scope-block'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!visualUnknown)
          line(AvaGlyphKind.eye, visual, result.visualPages.isEmpty ? p.textSecondary : p.iris, const ValueKey('scope-visual')),
        line(AvaGlyphKind.document, text, p.lumen, const ValueKey('scope-text')),
      ],
    );
    if (!framed) return body;
    return AvaPanel(padding: const EdgeInsetsDirectional.all(AvaSpace.s3), radius: AvaRadius.control, child: body);
  }
}

class _SectionTabs extends StatelessWidget {
  const _SectionTabs({required this.sections, required this.value, required this.onChanged});
  final List<PlateSection> sections;
  final PlateSection value;
  final ValueChanged<PlateSection> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    String label(PlateSection s) => switch (s) {
      PlateSection.summary => l.tabSummary,
      PlateSection.text => l.tabText,
      PlateSection.fields => l.tabFields,
      PlateSection.details => l.tabDetails,
    };
    return Semantics(
      container: true,
      label: l.readingTabs,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in sections)
                AvaPressable(
                  key: ValueKey('tab-${s.name}'),
                  onTap: () => onChanged(s),
                  selected: s == value,
                  semanticLabel: label(s),
                  excludeChildSemantics: true,
                  radius: AvaRadius.control,
                  child: AnimatedContainer(
                    duration: context.motion(AvaDurations.quick),
                    constraints: const BoxConstraints(minHeight: AvaLayout.touchMinTarget),
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: s == value ? p.ion : const Color(0x00000000), width: 3),
                      ),
                    ),
                    child: Text(
                      label(s),
                      style: ava.text.label.weight(s == value ? 600 : 500).copyWith(
                        color: s == value ? p.textPrimary : p.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A content action (Copy, Listen, Export…): framed pill, 48dp target.
class _ContentAction extends StatelessWidget {
  const _ContentAction({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.active = false,
    this.semanticLabel,
  });
  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => ContentAction(
    glyph: glyph,
    label: label,
    onTap: onTap,
    active: active,
    semanticLabel: semanticLabel,
  );
}

/// Shared pill action used beside content (plate sections, answers).
class ContentAction extends StatelessWidget {
  const ContentAction({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.active = false,
    this.semanticLabel,
    this.dense = false,
  });
  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final String? semanticLabel;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final color = active ? p.ion : p.textPrimary;
    return AvaPressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? label,
      toggled: active ? true : null,
      excludeChildSemantics: true,
      radius: AvaRadius.round,
      minSize: Size(AvaLayout.touchMinTarget, dense ? AvaLayout.touchMinTargetDense : AvaLayout.touchMinTarget),
      child: Center(
        widthFactor: 1,
        child: Container(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3, vertical: 6),
          decoration: BoxDecoration(
            color: active ? p.ionSubtle : p.surface,
            borderRadius: BorderRadius.circular(AvaRadius.round),
            border: Border.all(color: active ? p.ion : p.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvaGlyph(glyph, size: 18, color: color),
              const SizedBox(width: AvaSpace.s2),
              Flexible(child: Text(label, style: ava.text.label.copyWith(color: color))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Listen ⇄ Stop for one piece of content.
class _ListenAction extends ConsumerWidget {
  const _ListenAction({required this.speechKey, required this.onTap});
  final String speechKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenAction(speechKey: speechKey, onTap: onTap);
}

class ListenAction extends ConsumerWidget {
  const ListenAction({super.key, required this.speechKey, required this.onTap, this.label, this.dense = false});
  final String speechKey;
  final VoidCallback? onTap;
  final String? label;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final speech = ref.watch(speechServiceProvider);
    final key = ref.watch(speakingKeyProvider);
    return ValueListenableBuilder<bool>(
      valueListenable: speech.speaking,
      builder: (context, speaking, _) {
        final mine = speaking && key == speechKey;
        return ContentAction(
          glyph: mine ? AvaGlyphKind.stop : AvaGlyphKind.speak,
          label: mine ? l.toolStop : l.toolListen,
          semanticLabel: mine ? l.toolStop : (label ?? l.toolListen),
          active: mine,
          dense: dense,
          onTap: onTap,
        );
      },
    );
  }
}

class KeyValueRow extends StatelessWidget {
  const KeyValueRow({super.key, required this.k, required this.v});
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(k, style: ava.text.small)),
          const SizedBox(width: AvaSpace.s3),
          Expanded(
            flex: 3,
            child: Text(
              v,
              textDirection: dataDirection(v),
              style: ava.text.body.copyWith(color: ava.palette.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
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
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2, horizontal: AvaSpace.s1),
        decoration: BoxDecoration(
          color: selected ? p.lumen.withValues(alpha: 0.10) : null,
          border: Border(bottom: BorderSide(color: p.hairline)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 36,
              child: Text(
                (block.lineIndex + 1).toString().padLeft(2, '0'),
                style: ava.text.data.copyWith(color: annotation.located ? p.lumen : p.textSecondary),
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

/// Confidence as a short gauge + mono value.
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
          width: 36,
          height: 3,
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
    final kLang = detectLanguage(field.key);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(field.key, textDirection: directionFor(kLang), style: ava.forContent(kLang).small),
              ),
              Text(
                '${field.kind}  ${formatConfidence(field.confidence)}',
                textDirection: TextDirection.ltr,
                style: ava.text.data.copyWith(color: p.textSecondary),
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
                      Text(k, style: ava.text.small),
                      const SizedBox(height: 2),
                      Text(
                        v,
                        textDirection: TextDirection.ltr,
                        style: ava.text.data.copyWith(color: p.textPrimary, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (m.dominantColors.isNotEmpty) ...[
          const SizedBox(height: AvaSpace.s4),
          Text(l.measureColors, style: ava.text.small),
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
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 16,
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
                  ),
                  const SizedBox(height: AvaSpace.s2),
                  Wrap(
                    spacing: AvaSpace.s3,
                    runSpacing: AvaSpace.s1,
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
