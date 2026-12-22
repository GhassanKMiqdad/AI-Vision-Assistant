import 'dart:math' as math;
import 'dart:ui' show ImageDescriptor, ImmutableBuffer;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/ava_typography.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/annotations.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/sheets.dart';
import '../../core/widgets/viewfinder.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart' show ImageVariant;
import '../settings/settings_controller.dart';
import 'agent_controller.dart';
import 'agent_trace.dart';
import 'inspect_view.dart';
import 'plate_view.dart';
import 'session_controller.dart';
import 'speech_service.dart';

/// One reading session: a collapsible source (with page navigation for
/// documents and an inspect mode), the reading (summary first), and the
/// conversation with a keyboard-safe composer.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, required this.sessionId, this.fresh = false});
  final String sessionId;

  /// Just uploaded: run the first reading automatically.
  final bool fresh;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  String? _selected;
  bool _autoRan = false;
  int _page = 1;
  bool _sourceOpen = true;
  AvaLanguage? _answerLanguage;
  final _composerFocus = FocusNode();
  final _readingScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _composerFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _composerFocus.dispose();
    _readingScroll.dispose();
    super.dispose();
  }

  AvaLanguage get answerLanguage => _answerLanguage ?? ref.read(settingsProvider).language;

  void _showPage(int page) {
    if (page == _page) return;
    setState(() {
      _page = page;
      _selected = null;
    });
  }

  void _openGrounding(String analysisId) {
    ref.read(sessionControllerProvider(widget.sessionId).notifier).focusAnalysis(analysisId);
    setState(() => _selected = null);
    if (_readingScroll.hasClients) {
      _readingScroll.animateTo(0, duration: context.motion(AvaDurations.base), curve: AvaCurves.settle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final provider = sessionControllerProvider(widget.sessionId);
    final async = ref.watch(provider);
    final origin = ref.watch(appConfigProvider).apiOrigin;
    // Keep the answer language in step with the UI until chosen explicitly.
    ref.watch(settingsProvider.select((s) => s.language));

    ref.listen(provider, (_, next) {
      final v = next.value;
      if (widget.fresh && !_autoRan && v != null && v.detail.analyses.isEmpty && !v.busy) {
        _autoRan = true;
        ref.read(provider.notifier).run(AnalysisKind.describe);
      }
    });

    final agentProvider = agentControllerProvider(widget.sessionId);
    final agent = ref.watch(agentProvider);
    ref.listen(agentProvider, (prev, next) {
      final message = agentAnnouncement(l, prev, next, origin: origin);
      if (message != null && context.mounted) {
        SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context));
      }
    });

    final view = async.value;
    // The iris analyses only while a real request is in flight.
    final iris = agent.running
        ? IrisState.analysing
        : (view?.iris ?? (async.hasError ? IrisState.error : IrisState.ingest));
    final title = view == null ? '' : (view.detail.title.isEmpty ? l.untitled : view.detail.title);

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: const BackGlyphButton(),
        title: TopBarTitle(
          title,
          // With reduced motion the iris is still, so its state is written out.
          subtitle: view == null
              ? null
              : [
                  l.plateNumber(formatPlateNumber(view.detail.plateNumber)),
                  if (context.reduceMotion) iris.status(l),
                ].join(' · '),
        ),
        actions: [
          IrisView(key: const ValueKey('session-iris'), state: iris, size: 24),
          const SizedBox(width: AvaSpace.s1),
          if (view != null) ...[
            GlyphButton(
              key: const ValueKey('session-pin'),
              glyph: view.detail.pinned ? AvaGlyphKind.pinned : AvaGlyphKind.pin,
              label: view.detail.pinned ? l.unpin : l.pin,
              selected: view.detail.pinned,
              color: view.detail.pinned ? ava.palette.ion : null,
              onPressed: () => ref.read(provider.notifier).togglePin().catchError((Object e) {
                if (e is ApiException && context.mounted) {
                  showAvaToast(context, describeApiError(l, e, origin: origin));
                }
              }),
            ),
            GlyphButton(
              key: const ValueKey('session-more'),
              glyph: AvaGlyphKind.more,
              label: l.sessionActions,
              onPressed: () => _menu(context, view),
            ),
          ],
        ],
      ),
      body: async.when(
        skipLoadingOnReload: true,
        loading: () => const Padding(
          padding: EdgeInsetsDirectional.all(AvaSpace.s4),
          child: Align(alignment: AlignmentDirectional.topStart, child: IrisView(state: IrisState.ingest, size: 48)),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsetsDirectional.all(AvaSpace.s4),
          child: StateNotice(
            kind: NoticeKind.error,
            title: l.sessionLoadFailed,
            body: e is ApiException ? describeApiError(l, e, origin: origin) : l.errGeneric,
            actionLabel: l.tryAgain,
            onAction: () => ref.invalidate(provider),
          ),
        ),
        data: (v) => _Body(
          view: v,
          selected: _selected,
          onSelect: (id) => setState(() => _selected = id),
          page: math.min(_page, v.detail.pageCount),
          onShowPage: _showPage,
          sourceOpen: _sourceOpen && !_composerFocus.hasFocus,
          onToggleSource: () => setState(() {
            _sourceOpen = !(_sourceOpen && !_composerFocus.hasFocus);
            if (_sourceOpen) _composerFocus.unfocus();
          }),
          origin: origin,
          scroll: _readingScroll,
          answerLanguage: answerLanguage,
          onOpenGrounding: _openGrounding,
        ),
      ),
      bottom: view == null
          ? null
          : _Composer(
              sessionId: widget.sessionId,
              busy: view.pendingQuestion != null || agent.running,
              focusNode: _composerFocus,
              answerLanguage: answerLanguage,
              onAnswerLanguage: (lang) => setState(() => _answerLanguage = lang),
            ),
    );
  }

  Future<void> _menu(BuildContext context, SessionView view) async {
    final l = context.l10n;
    final choice = await showActionSheet(
      context,
      title: view.detail.title.isEmpty ? l.untitled : view.detail.title,
      actions: [
        SheetAction('rename', l.rename, AvaGlyphKind.edit),
        SheetAction('delete', l.delete, AvaGlyphKind.trash, danger: true),
      ],
    );
    if (!context.mounted) return;
    if (choice == 'rename') await _rename(context, view);
    if (choice == 'delete' && context.mounted) await _delete(context);
  }

  Future<void> _rename(BuildContext context, SessionView view) async {
    final l = context.l10n;
    final title = await showRenameDialog(context, initial: view.detail.title);
    if (title == null || !context.mounted) return;
    try {
      await ref.read(sessionControllerProvider(widget.sessionId).notifier).rename(title);
      if (context.mounted) showAvaToast(context, l.renamed);
    } on ApiException catch (e) {
      if (context.mounted) showAvaToast(context, describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final l = context.l10n;
    final ok = await showAvaConfirm(
      context,
      title: l.deleteSessionTitle,
      body: l.deleteSessionBody,
      confirm: l.delete,
      cancel: l.cancel,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(sessionControllerProvider(widget.sessionId).notifier).delete();
      if (!context.mounted) return;
      showAvaToast(context, l.plateDeleted);
      context.canPop() ? context.pop() : context.go(Routes.workspace);
    } on ApiException catch (e) {
      if (context.mounted) {
        showAvaToast(context, describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin));
      }
    }
  }
}

/// Region annotations on [page] (boxes are relative to that page's image).
/// Objects come from the image model, which only sees the first page.
List<PlateAnnotation> regionsOnPage(AnalysisResult? r, int page) {
  if (r == null) return const [];
  final text = textAnnotations(r);
  return [
    if (page == 1) ...perceptionAnnotations(r),
    for (final (i, t) in text.indexed)
      if (r.textBlocks[i].page == page) t,
  ];
}

class _Body extends StatelessWidget {
  const _Body({
    required this.view,
    required this.selected,
    required this.onSelect,
    required this.page,
    required this.onShowPage,
    required this.sourceOpen,
    required this.onToggleSource,
    required this.origin,
    required this.scroll,
    required this.answerLanguage,
    required this.onOpenGrounding,
  });
  final SessionView view;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final int page;
  final ValueChanged<int> onShowPage;
  final bool sourceOpen;
  final VoidCallback onToggleSource;
  final String origin;
  final ScrollController scroll;
  final AvaLanguage answerLanguage;
  final ValueChanged<String> onOpenGrounding;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(
      builder: (context, c) {
        final reading = _Reading(
          view: view,
          selected: selected,
          onSelect: onSelect,
          origin: origin,
          page: page,
          onShowPage: onShowPage,
          scroll: scroll,
          answerLanguage: answerLanguage,
          onOpenGrounding: onOpenGrounding,
        );
        // Tablet / landscape: stage and reading side by side (the stage sits
        // on the start side, so on the right in Arabic).
        if (c.maxWidth >= AvaBreakpoint.medium) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 7,
                child: _SourcePanel(
                  view: view,
                  selected: selected,
                  onSelect: onSelect,
                  page: page,
                  onShowPage: onShowPage,
                  open: true,
                  onToggle: null,
                  height: null,
                ),
              ),
              const HairlineDivider(vertical: true),
              Expanded(flex: 5, child: reading),
            ],
          );
        }
        // Short viewports (keyboard, large text, landscape phones) keep the
        // reading usable by folding the source to its one-line bar.
        final open = sourceOpen && !keyboard && c.maxHeight >= 400;
        final stageH = math.max(150.0, math.min(c.maxHeight * 0.36, c.maxWidth * 0.8));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SourcePanel(
              view: view,
              selected: selected,
              onSelect: onSelect,
              page: page,
              onShowPage: onShowPage,
              open: open,
              onToggle: onToggleSource,
              height: stageH,
            ),
            Expanded(child: reading),
          ],
        );
      },
    );
  }
}

/// The image of one page (page 1 is the session preview, shared with the
/// list thumbnail via Hero).
class _PageImage extends ConsumerWidget {
  const _PageImage({required this.sessionId, required this.page});
  final String sessionId;
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = page == 1
        ? ref.watch(sessionImageProvider(sessionId))
        : ref.watch(pageImageProvider((sessionId: sessionId, page: page, variant: ImageVariant.preview)));
    final ava = AvaTheme.of(context);
    return bytes.when(
      data: (b) {
        final image = Image.memory(b, fit: BoxFit.fill, gaplessPlayback: true);
        return page == 1 ? Hero(tag: 'plate-image-$sessionId', child: image) : image;
      },
      loading: () => ColoredBox(color: ava.palette.sunken),
      error: (_, _) => ColoredBox(
        color: ava.palette.sunken,
        child: Center(child: AvaGlyph(AvaGlyphKind.library, color: ava.palette.textSecondary)),
      ),
    );
  }
}

/// Reads a page image's real aspect ratio (later pages may differ from the
/// first) so normalised boxes land exactly.
class PageAspect extends ConsumerWidget {
  const PageAspect({super.key, required this.sessionId, required this.page, required this.fallback, required this.builder});
  final String sessionId;
  final int page;
  final double fallback;
  final Widget Function(BuildContext context, double aspect) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (page == 1) return builder(context, fallback);
    final aspect = ref.watch(pageAspectProvider((sessionId: sessionId, page: page, variant: ImageVariant.preview)));
    return builder(context, aspect.value ?? fallback);
  }
}

final pageAspectProvider = FutureProvider.autoDispose.family<double, PageImageKey>((ref, k) async {
  final bytes = await ref.watch(pageImageProvider(k).future);
  final buffer = await ImmutableBuffer.fromUint8List(bytes);
  final descriptor = await ImageDescriptor.encoded(buffer);
  final aspect = descriptor.height == 0 ? 1.0 : descriptor.width / descriptor.height;
  descriptor.dispose();
  buffer.dispose();
  return aspect;
});

class _SourcePanel extends StatelessWidget {
  const _SourcePanel({
    required this.view,
    required this.selected,
    required this.onSelect,
    required this.page,
    required this.onShowPage,
    required this.open,
    required this.onToggle,
    required this.height,
  });
  final SessionView view;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final int page;
  final ValueChanged<int> onShowPage;
  final bool open;
  final VoidCallback? onToggle;

  /// Stage height; `null` fills the available height (side-by-side layout).
  final double? height;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final d = view.detail;
    final img = d.image;
    final pages = d.pageCount;
    final regions = regionsOnPage(view.current?.result, page);
    final orientation = switch (img.orientation) {
      'portrait' => l.orientationPortrait,
      'square' => l.orientationSquare,
      _ => l.orientationLandscape,
    };
    final meta = [
      if (page == 1) '${img.width}×${img.height}',
      if (page == 1) formatBytes(img.sizeBytes),
      mimeToken(img.originalMimeType),
      if (pages > 1) l.pageOf(page, pages),
      if (pages == 1) ava.text.microCase(orientation),
    ];

    void inspect() => openInspect(
      context,
      title: d.title.isEmpty ? l.untitled : d.title,
      pageLabel: pages > 1 ? l.pageOf(page, pages) : null,
      aspectRatio: img.aspectRatio,
      sessionId: d.id,
      page: page,
      image: _PageImage(sessionId: d.id, page: page),
      regions: regions,
    );

    if (!open) {
      return AnimatedSize(
        duration: context.motion(AvaDurations.base),
        curve: AvaCurves.settle,
        alignment: AlignmentDirectional.topStart,
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.hairline)),
          ),
          child: AvaPressable(
            key: const ValueKey('source-expand'),
            onTap: onToggle,
            semanticLabel: l.sourceShow,
            excludeChildSemantics: true,
            radius: 0,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s2, AvaSpace.s2, AvaSpace.s2),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox.square(dimension: 40, child: _PageThumbImage(sessionId: d.id, page: page)),
                  ),
                  const SizedBox(width: AvaSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.sourceShow, style: ava.text.label.weight(600)),
                        Text(
                          meta.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ava.text.data.copyWith(color: p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  AvaGlyph(AvaGlyphKind.expand, color: p.textSecondary),
                  const SizedBox(width: AvaSpace.s2),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final stage = StageSurface(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s2, AvaSpace.s3, AvaSpace.s1),
        child: Viewfinder(
          active: true,
          inset: AvaSpace.s3,
          bracket: 14,
          child: Semantics(
            container: true,
            label: l.stageSemantics(img.width, img.height),
            child: PageAspect(
              sessionId: d.id,
              page: page,
              fallback: img.aspectRatio,
              builder: (context, aspect) => FramedImage(
                aspectRatio: aspect,
                image: _PageImage(sessionId: d.id, page: page),
                overlay: RegionOverlay(annotations: regions, selectedId: selected, onSelect: onSelect),
              ),
            ),
          ),
        ),
      ),
    );

    final toolbar = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, 0, AvaSpace.s2, 0),
      child: Row(
        children: [
          Expanded(child: MetaStrip(items: meta)),
          ContentAction(
            key: const ValueKey('source-inspect'),
            glyph: AvaGlyphKind.zoom,
            label: l.inspect,
            dense: true,
            onTap: inspect,
          ),
          if (onToggle != null)
            GlyphButton(
              key: const ValueKey('source-collapse'),
              glyph: AvaGlyphKind.collapse,
              label: l.sourceHide,
              onPressed: onToggle,
            ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Column(
        mainAxisSize: height == null ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (height == null) Expanded(child: stage) else SizedBox(height: height, child: stage),
          toolbar,
          if (pages > 1) _PageStrip(sessionId: d.id, pages: pages, page: page, onShowPage: onShowPage),
        ],
      ),
    );
  }
}

class _PageThumbImage extends ConsumerWidget {
  const _PageThumbImage({required this.sessionId, required this.page});
  final String sessionId;
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = page == 1
        ? ref.watch(sessionThumbProvider(sessionId))
        : ref.watch(pageImageProvider((sessionId: sessionId, page: page, variant: ImageVariant.thumb)));
    final p = AvaTheme.of(context).palette;
    return bytes.when(
      data: (b) => Image.memory(b, fit: BoxFit.cover, cacheWidth: 160, gaplessPlayback: true),
      loading: () => ColoredBox(color: p.sunken),
      error: (_, _) => ColoredBox(
        color: p.sunken,
        child: Center(child: AvaGlyph(AvaGlyphKind.document, size: 18, color: p.textSecondary)),
      ),
    );
  }
}

/// Page navigation for documents: real page thumbnails (pages endpoint,
/// `variant=thumb`); the selected page is framed in Ion and labelled bold.
class _PageStrip extends StatelessWidget {
  const _PageStrip({required this.sessionId, required this.pages, required this.page, required this.onShowPage});
  final String sessionId;
  final int pages;
  final int page;
  final ValueChanged<int> onShowPage;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Semantics(
      container: true,
      label: l.pagesLabel,
      child: SizedBox(
        height: 92,
        child: ListView.separated(
          key: const ValueKey('page-strip'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s1, AvaSpace.s4, AvaSpace.s2),
          itemCount: pages,
          separatorBuilder: (_, _) => const SizedBox(width: AvaSpace.s2),
          itemBuilder: (context, i) {
            final n = i + 1;
            final selected = n == page;
            return AvaPressable(
              key: ValueKey('page-thumb-$n'),
              onTap: () => onShowPage(n),
              semanticLabel: l.pageSelect(n),
              selected: selected,
              excludeChildSemantics: true,
              radius: AvaRadius.control,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: context.motion(AvaDurations.quick),
                    width: 46,
                    height: 58,
                    padding: const EdgeInsetsDirectional.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: selected ? p.ion : p.hairline, width: selected ? 2.5 : 1),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: _PageThumbImage(sessionId: sessionId, page: n),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$n',
                    style: ava.text.data.copyWith(color: selected ? p.textPrimary : p.textSecondary).weight(selected ? 600 : 400),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Reading extends ConsumerWidget {
  const _Reading({
    required this.view,
    required this.selected,
    required this.onSelect,
    required this.origin,
    required this.page,
    required this.onShowPage,
    required this.scroll,
    required this.answerLanguage,
    required this.onOpenGrounding,
  });
  final SessionView view;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final String origin;
  final int page;
  final ValueChanged<int> onShowPage;
  final ScrollController scroll;
  final AvaLanguage answerLanguage;
  final ValueChanged<String> onOpenGrounding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ctrl = ref.read(sessionControllerProvider(view.detail.id).notifier);
    final current = view.current;
    final kind = view.kind;

    Widget plate;
    if (view.running == kind) {
      plate = StateNotice(
        key: const ValueKey('plate-analysing'),
        kind: NoticeKind.loading,
        title: l.analysingTitle,
        body: l.analysingBody,
      );
    } else if (view.runError != null) {
      final e = view.runError!;
      plate = StateNotice(
        key: const ValueKey('plate-run-error'),
        kind: NoticeKind.error,
        title: l.analysisFailedTitle,
        body: describeApiError(l, e, origin: origin),
        secondary: e.requestId == null ? null : l.requestId(e.requestId!),
        actionLabel: l.tryAgain,
        onAction: () => ctrl.run(kind),
      );
    } else if (current == null) {
      plate = StateNotice(
        key: const ValueKey('plate-empty'),
        kind: NoticeKind.empty,
        title: l.notYetRead,
        body: l.notYetReadBody,
        actionLabel: switch (kind) {
          AnalysisKind.describe => l.runDescribe,
          AnalysisKind.ocr => l.runOcr,
          AnalysisKind.document => l.runDocument,
        },
        onAction: view.busy ? null : () => ctrl.run(kind),
      );
    } else if (current.isFailed || current.result == null) {
      plate = StateNotice(
        key: const ValueKey('plate-failed'),
        kind: NoticeKind.error,
        title: l.analysisFailedTitle,
        body: describeErrorBody(l, current.error, origin: origin),
        secondary: current.error?.requestId == null ? null : l.requestId(current.error!.requestId!),
        actionLabel: l.rerun,
        onAction: view.busy ? null : () => ctrl.run(kind),
      );
    } else {
      plate = PlateView(
        key: ValueKey('plate-${current.id}'),
        analysis: current,
        plateNumber: view.detail.plateNumber,
        sequence: view.currentSequence,
        selectedId: selected,
        onSelect: onSelect,
        aspectRatio: view.detail.image.aspectRatio,
        pageCount: view.detail.pageCount,
        onShowPage: onShowPage,
        olderReading: view.showingOlder,
        onShowLatest: () => ctrl.select(kind),
        image: Image(
          image: MemoryImage(ref.watch(sessionImageProvider(view.detail.id)).value ?? _transparent),
          fit: BoxFit.fill,
        ),
        onRerun: view.busy ? null : () => ctrl.run(kind),
      );
    }

    final agentCtrl = ref.read(agentControllerProvider(view.detail.id).notifier);
    final agent = ref.watch(agentControllerProvider(view.detail.id));
    final live = agentIsLive(agent, view.detail);
    final entries = buildInterview(
      view.detail.messages,
      pendingQuestion: view.pendingQuestion,
      exclude: live ? agentExclusions(agent) : const {},
    );
    final failure = view.askFailure;
    final hasAgentAnswers = view.detail.messages.any((m) => m.isAgent);
    final runs = hasAgentAnswers
        ? ref.watch(agentRunsProvider(view.detail.id)).value ?? const <AgentRun>[]
        : const <AgentRun>[];
    final agentRepo = ref.read(agentRepositoryProvider);
    final sid = view.detail.id;

    AgentRun? runFor(Message answer) {
      if (agent.run?.assistantMessageId == answer.id || agent.answer?.id == answer.id) return agent.run;
      for (final r in runs) {
        if (r.assistantMessageId == answer.id) return r;
      }
      return null;
    }

    void openLog({AgentRun? run, Message? answer}) {
      showExecutionLog(
        context,
        load: () async {
          final id = run?.id ?? (answer == null ? null : (await agentRepo.runForMessage(sid, answer.id))?.id);
          return id == null ? null : agentRepo.detail(sid, id);
        },
      );
    }

    void ask(String q) => ctrl.ask(q, language: answerLanguage);

    return LayoutBuilder(
      builder: (context, c) {
        final gutter = c.maxWidth >= AvaBreakpoint.medium ? AvaLayout.gutterMedium : AvaLayout.gutterCompact;
        return CustomScrollView(
          controller: scroll,
          slivers: [
            SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(gutter, AvaSpace.s4, gutter, 0),
              sliver: SliverToBoxAdapter(
                child: _KindSelector(
                  value: kind,
                  analysed: {for (final a in view.detail.analyses) a.kind},
                  running: view.running,
                  onSelect: (k) {
                    onSelect(null);
                    ctrl.select(k);
                  },
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(gutter, AvaSpace.s5, gutter, 0),
              sliver: SliverToBoxAdapter(
                child: AnimatedSwitcher(
                  duration: context.motion(AvaDurations.deliberate),
                  switchInCurve: AvaCurves.focus,
                  switchOutCurve: AvaCurves.exit,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: context.reduceMotion
                        ? child
                        : ScaleTransition(
                            scale: Tween(begin: AvaMotion.focusScale, end: 1.0).animate(anim),
                            alignment: Alignment.topCenter,
                            child: child,
                          ),
                  ),
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: AlignmentDirectional.topStart, children: [...previous, ?current]),
                  child: plate,
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(gutter, AvaSpace.s6, gutter, AvaSpace.s6),
              sliver: SliverList.list(
                children: [
                  SectionLabel(l.conversation),
                  const SizedBox(height: AvaSpace.s1),
                  InterviewThread(
                    entries: entries,
                    onRetry: ask,
                    origin: origin,
                    showEmpty: !live,
                    onRetryAgent: (t) => agentCtrl.start(t, language: answerLanguage),
                    answerActions: (context, entry) => _AnswerActions(
                      answer: entry.answer!,
                      detail: view.detail,
                      onOpenGrounding: onOpenGrounding,
                    ),
                    agentTrace: (context, entry) {
                      final answer = entry.answer!;
                      final run = runFor(answer);
                      final ownTrace = agent.answer?.id == answer.id && agent.steps.isNotEmpty;
                      if (run == null && !ownTrace) return null;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (run != null)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(start: kInterviewMargin, bottom: AvaSpace.s4),
                              child: AgentPermissionsLine(permissions: run.permissions),
                            ),
                          if (ownTrace)
                            AgentTrace(
                              steps: agent.steps,
                              running: false,
                              durationMs: run?.durationMs,
                              toolCount: run?.toolCallCount,
                            ),
                        ],
                      );
                    },
                    agentFooter: (context, entry) {
                      final answer = entry.answer!;
                      final run = runFor(answer);
                      return AgentAnswerFooter(
                        run: run,
                        provider: answer.provider,
                        onOpenLog: () => openLog(run: run, answer: answer),
                      );
                    },
                  ),
                  if (live)
                    AgentLiveEntry(
                      view: agent,
                      index: entries.length + 1,
                      origin: origin,
                      onCancel: agentCtrl.cancel,
                      onRetry: agentCtrl.retry,
                      onOpenLog: agent.run == null || agent.running ? null : () => openLog(run: agent.run),
                    ),
                  if (failure != null)
                    _LocalFailure(
                      question: failure.$1,
                      error: failure.$2,
                      origin: origin,
                      onRetry: () => ask(failure.$1),
                      index: entries.length + (live ? 1 : 0) + 1,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Copy · Listen beside each answer, and — only when the API recorded it —
/// a link to the reading the answer was grounded on.
class _AnswerActions extends ConsumerWidget {
  const _AnswerActions({required this.answer, required this.detail, required this.onOpenGrounding});
  final Message answer;
  final SessionDetail detail;
  final ValueChanged<String> onOpenGrounding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (answer.isFailed || answer.content.trim().isEmpty) return const SizedBox.shrink();
    final groundingId = answer.groundingAnalysisId;
    final grounding = groundingId == null ? null : detail.analysisById(groundingId);
    final key = 'answer-${answer.id}';
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: AvaSpace.s2),
      child: Wrap(
        spacing: AvaSpace.s2,
        runSpacing: AvaSpace.s1,
        children: [
          ContentAction(
            key: ValueKey('answer-copy-${answer.id}'),
            glyph: AvaGlyphKind.copy,
            label: l.toolCopy,
            semanticLabel: l.answerCopy,
            dense: true,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: answer.content));
              if (context.mounted) showAvaToast(context, l.toolCopied);
            },
          ),
          ListenAction(
            key: ValueKey('answer-listen-${answer.id}'),
            speechKey: key,
            label: l.answerListen,
            dense: true,
            onTap: () async {
              final ok = await toggleSpeech(
                ref,
                key: key,
                text: answer.content,
                language: AvaLanguage.parse(detectLanguage(answer.content)),
                rate: ref.read(settingsProvider).speechRate,
              );
              if (!ok && context.mounted) showAvaToast(context, l.speechUnavailable);
            },
          ),
          if (grounding != null)
            ContentAction(
              key: ValueKey('grounding-${answer.id}'),
              glyph: AvaGlyphKind.document,
              label: l.groundedOn(
                (detail.analyses.indexOf(grounding) + 1).toString().padLeft(2, '0'),
                kindLabel(l, grounding.kind),
              ),
              dense: true,
              onTap: () => onOpenGrounding(grounding.id),
            ),
        ],
      ),
    );
  }
}

final _transparent = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// A question the API never received (transport failure). Kept on screen,
/// never lost, with retry.
class _LocalFailure extends StatelessWidget {
  const _LocalFailure({
    required this.question,
    required this.error,
    required this.origin,
    required this.onRetry,
    required this.index,
  });
  final String question;
  final ApiException error;
  final String origin;
  final VoidCallback onRetry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final failed = Message(
      id: 'local',
      sessionId: '',
      role: MessageRole.assistant,
      content: '',
      provider: null,
      status: AnalysisStatus.failed,
      error: ErrorBody(
        code: error.code,
        message: describeApiError(l, error, origin: origin),
        requestId: error.requestId,
      ),
      createdAt: DateTime.now().toUtc(),
    );
    return InterviewThread(
      entries: [InterviewEntry(index: index, question: question, answer: failed)],
      onRetry: (_) => onRetry(),
      origin: origin,
    );
  }
}

/// Describe / Read text / Document: which reading to show (or run).
class _KindSelector extends StatelessWidget {
  const _KindSelector({required this.value, required this.analysed, required this.running, required this.onSelect});
  final AnalysisKind value;
  final Set<AnalysisKind> analysed;
  final AnalysisKind? running;
  final ValueChanged<AnalysisKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    Widget option(AnalysisKind k) {
      final selected = k == value;
      return AvaPressable(
        key: ValueKey('kind-${k.wire}'),
        onTap: () => onSelect(k),
        selected: selected,
        semanticLabel: kindLabel(l, k),
        semanticHint: running == k ? l.statusAnalysing : null,
        excludeChildSemantics: true,
        radius: AvaRadius.control - 2,
        minSize: const Size(AvaLayout.touchMinTarget, AvaLayout.touchMinTarget),
        child: AnimatedContainer(
          duration: context.motion(AvaDurations.quick),
          constraints: const BoxConstraints(minHeight: AvaLayout.touchMinTarget),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: AvaSpace.s1),
          decoration: BoxDecoration(
            color: selected ? p.raised : null,
            borderRadius: BorderRadius.circular(AvaRadius.control - 2),
            border: Border.all(color: selected ? p.ion : const Color(0x00000000), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (running == k)
                const IrisView(state: IrisState.analysing, size: 14)
              else if (analysed.contains(k))
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: p.lumen, shape: BoxShape.circle),
                ),
              if (running == k || analysed.contains(k)) const SizedBox(width: AvaSpace.s2),
              Flexible(
                child: Text(
                  kindLabel(l, k),
                  textAlign: TextAlign.center,
                  style: ava.text.label.weight(selected ? 600 : 500).copyWith(
                    color: selected ? p.textPrimary : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: l.readingKind,
      child: Container(
        padding: const EdgeInsetsDirectional.all(3),
        decoration: BoxDecoration(
          color: p.sunken,
          borderRadius: BorderRadius.circular(AvaRadius.control),
          border: Border.all(color: p.hairline),
        ),
        child: MediaQuery.textScalerOf(context).scale(1) > 1.4
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final k in AnalysisKind.values) option(k)],
              )
            : Row(children: [for (final k in AnalysisKind.values) Expanded(child: option(k))]),
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({
    required this.sessionId,
    required this.busy,
    required this.focusNode,
    required this.answerLanguage,
    required this.onAnswerLanguage,
  });
  final String sessionId;
  final bool busy;
  final FocusNode focusNode;
  final AvaLanguage answerLanguage;
  final ValueChanged<AvaLanguage> onAnswerLanguage;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _c = TextEditingController();
  String? _error;
  bool _explainAgent = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send(ComposerMode mode) {
    final l = context.l10n;
    final max = ref.read(uploadLimitsProvider).maxQuestionChars;
    final q = _c.text.trim();
    if (q.isEmpty || widget.busy) return;
    if (q.length > max) {
      setState(() => _error = l.questionTooLong(max));
      return;
    }
    setState(() => _error = null);
    _c.clear();
    if (mode == ComposerMode.agent) {
      ref.read(agentControllerProvider(widget.sessionId).notifier).start(q, language: widget.answerLanguage);
    } else {
      ref.read(sessionControllerProvider(widget.sessionId).notifier).ask(q, language: widget.answerLanguage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final agentProvider = agentControllerProvider(widget.sessionId);
    final agent = ref.watch(agentProvider);
    final agentCtrl = ref.read(agentProvider.notifier);
    final caps = ref.watch(capabilitiesProvider).value;
    final available = caps?.agentAvailable ?? false;
    final mode = available ? agent.mode : ComposerMode.ask;
    final serverNote = caps?.agent.note;
    final canSend = !widget.busy && _c.text.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s1, AvaSpace.s3, AvaSpace.s2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AvaSpace.s2,
            children: [
              _ModeSwitch(
                mode: mode,
                agentAvailable: available,
                enabled: !agent.running,
                onChanged: (m) {
                  setState(() => _explainAgent = false);
                  agentCtrl.setMode(m);
                },
                onUnavailable: () => setState(() => _explainAgent = !_explainAgent),
              ),
              _AnswerLanguage(value: widget.answerLanguage, onChanged: widget.onAnswerLanguage),
            ],
          ),
          if (mode == ComposerMode.agent)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _WriteToggle(value: agent.allowWrite, onChanged: agent.running ? null : agentCtrl.setAllowWrite),
            ),
          if (_explainAgent && !available)
            Padding(
              key: const ValueKey('agent-unavailable-note'),
              padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s2),
              child: AvaMessage(
                tone: MessageTone.warning,
                text: l.agentUnavailable,
                action: serverNote == null || serverNote.isEmpty
                    ? null
                    : Text(serverNote, style: ava.text.data.copyWith(color: p.textSecondary)),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s2),
              child: AvaMessage(tone: MessageTone.danger, text: _error!),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Semantics(
                  label: mode == ComposerMode.agent ? l.agentComposerHint : l.composerHint,
                  child: TextField(
                    key: const ValueKey('composer'),
                    controller: _c,
                    focusNode: widget.focusNode,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(mode),
                    style: ava.text.body,
                    decoration: InputDecoration(
                      hintText: mode == ComposerMode.agent ? l.agentComposerHint : l.composerHint,
                      filled: true,
                      fillColor: p.raised,
                      isDense: false,
                      contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s4, vertical: 13),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AvaRadius.card),
                        borderSide: BorderSide(color: p.lineStrong),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AvaRadius.card),
                        borderSide: BorderSide(color: p.lineStrong.withValues(alpha: 0.7)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AvaRadius.card),
                        borderSide: BorderSide(color: p.ion, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AvaSpace.s2),
              if (agent.running)
                _RoundAction(
                  key: const ValueKey('composer-stop'),
                  glyph: AvaGlyphKind.stop,
                  label: l.agentStop,
                  filled: false,
                  onPressed: agentCtrl.cancel,
                )
              else
                _RoundAction(
                  key: const ValueKey('composer-send'),
                  glyph: AvaGlyphKind.send,
                  label: mode == ComposerMode.agent ? l.agentStart : l.composerSend,
                  filled: canSend,
                  onPressed: widget.busy ? null : () => _send(mode),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A 48dp round icon action (send / stop) with a mandatory label.
class _RoundAction extends StatelessWidget {
  const _RoundAction({super.key, required this.glyph, required this.label, required this.onPressed, required this.filled});
  final AvaGlyphKind glyph;
  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final p = AvaTheme.of(context).palette;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: AvaPressable(
        onTap: onPressed,
        semanticLabel: label,
        radius: AvaRadius.round,
        child: AnimatedContainer(
          duration: context.motion(AvaDurations.quick),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? p.ion : p.raised,
            border: Border.all(color: filled ? p.ion : p.lineStrong),
          ),
          child: Center(child: AvaGlyph(glyph, color: filled ? p.onIon : p.ion)),
        ),
      ),
    );
  }
}

/// The answer language, chosen independently of the interface language
/// (sent as `language` with each question).
class _AnswerLanguage extends StatelessWidget {
  const _AnswerLanguage({required this.value, required this.onChanged});
  final AvaLanguage value;
  final ValueChanged<AvaLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final name = value == AvaLanguage.ar ? l.langArabic : l.langEnglish;
    final other = value == AvaLanguage.ar ? AvaLanguage.en : AvaLanguage.ar;
    return AvaPressable(
      key: const ValueKey('answer-language'),
      onTap: () => onChanged(other),
      semanticLabel: '${l.answerLanguage}: $name',
      semanticHint: other == AvaLanguage.ar ? l.langArabic : l.langEnglish,
      excludeChildSemantics: true,
      radius: AvaRadius.round,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: AvaSpace.s1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AvaGlyph(AvaGlyphKind.language, size: 18, color: p.textSecondary),
            const SizedBox(width: AvaSpace.s2),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${l.answerLanguage} '),
                    TextSpan(
                      text: name,
                      style: ava.text.label.weight(600).copyWith(color: p.textPrimary),
                    ),
                  ],
                ),
                style: ava.text.label.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ask / Agent. Ion marks the human's choice. The agent option stays visible
/// when the server has no agent model, dimmed, and explains why instead of
/// switching.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.mode,
    required this.agentAvailable,
    required this.enabled,
    required this.onChanged,
    required this.onUnavailable,
  });

  final ComposerMode mode;
  final bool agentAvailable;
  final bool enabled;
  final ValueChanged<ComposerMode> onChanged;
  final VoidCallback onUnavailable;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;

    Widget tab(ComposerMode m, String label, {AvaGlyphKind? glyph, String? tag}) {
      final selected = mode == m;
      final dimmed = m == ComposerMode.agent && !agentAvailable;
      final color = dimmed ? p.textSecondary : (selected ? p.textPrimary : p.textSecondary);
      return AvaPressable(
        key: ValueKey('mode-${m.name}'),
        onTap: !enabled
            ? null
            : dimmed
            ? onUnavailable
            : () => onChanged(m),
        semanticLabel: dimmed ? '$label, ${l.agentUnavailableShort}' : label,
        semanticHint: dimmed ? l.agentUnavailable : null,
        selected: selected,
        excludeChildSemantics: true,
        radius: AvaRadius.control,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s2, AvaSpace.s3, AvaSpace.s3, AvaSpace.s2),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: selected ? p.ion : const Color(0x00000000), width: 3),
            ),
          ),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AvaSpace.s1,
            children: [
              if (glyph != null) AvaGlyph(glyph, size: 16, color: selected ? p.ion : color),
              Text(ava.text.microCase(label), style: ava.text.micro.copyWith(color: color, fontSize: 13)),
              if (tag != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: AvaSpace.s1),
                  child: Text(
                    ava.text.microCase(tag),
                    style: ava.text.micro.copyWith(color: p.textSecondary, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: l.composerModeLabel,
      container: true,
      child: Wrap(
        spacing: AvaSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          tab(ComposerMode.ask, l.modeAsk),
          tab(
            ComposerMode.agent,
            l.modeAgent,
            glyph: AvaGlyphKind.agent,
            tag: agentAvailable ? null : '— ${l.agentUnavailableShort}',
          ),
        ],
      ),
    );
  }
}

/// "Allow changes (tags & title)": a two-position switch. Off by default; it
/// grants the `write` permission for the next run only.
class _WriteToggle extends StatelessWidget {
  const _WriteToggle({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final on = value;
    return AvaPressable(
      key: const ValueKey('agent-allow-write'),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      semanticLabel: l.agentAllowWrite,
      semanticHint: l.agentAllowWriteHint,
      toggled: on,
      excludeChildSemantics: true,
      radius: AvaRadius.control,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: AvaSpace.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 20,
              padding: const EdgeInsetsDirectional.all(2),
              decoration: BoxDecoration(
                color: on ? p.ionSubtle : null,
                border: Border.all(color: on ? p.ion : p.lineStrong),
                borderRadius: BorderRadius.circular(AvaRadius.round),
              ),
              child: AnimatedAlign(
                duration: context.motion(AvaDurations.quick),
                curve: AvaCurves.shutter,
                alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: on ? p.ion : p.textSecondary, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(width: AvaSpace.s2),
            Flexible(
              child: Text(
                l.agentAllowWrite,
                style: ava.text.small.copyWith(color: on ? p.textPrimary : p.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
