import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/annotations.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/viewfinder.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'plate_view.dart';
import 'session_controller.dart';

/// Stage pinned on top, Reading scrolls beneath, interview composer at the
/// foot. One hero moment: the plate.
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = sessionControllerProvider(widget.sessionId);
    final async = ref.watch(provider);
    final origin = ref.watch(appConfigProvider).apiOrigin;

    ref.listen(provider, (_, next) {
      final v = next.value;
      if (widget.fresh && !_autoRan && v != null && v.detail.analyses.isEmpty && !v.busy) {
        _autoRan = true;
        ref.read(provider.notifier).run(AnalysisKind.describe);
      }
    });

    final view = async.value;
    final iris = view?.iris ?? (async.hasError ? IrisState.error : IrisState.ingest);

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: const BackGlyphButton(),
        title: TopBarTitle(
          view == null ? '' : l.plateNumber(formatPlateNumber(view.detail.plateNumber)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IrisView(key: const ValueKey('session-iris'), state: iris, size: 24),
              const SizedBox(width: AvaSpace.s2),
              Flexible(
                child: Text(
                  AvaTheme.of(context).text.microCase(iris.status(l)),
                  overflow: TextOverflow.ellipsis,
                  style: AvaTheme.of(context).text.micro
                      .copyWith(color: iris == IrisState.error ? AvaTheme.of(context).palette.danger : null),
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (view != null) ...[
            GlyphButton(
              glyph: view.detail.pinned ? AvaGlyphKind.pinned : AvaGlyphKind.pin,
              label: view.detail.pinned ? l.unpin : l.pin,
              selected: view.detail.pinned,
              color: view.detail.pinned ? AvaTheme.of(context).palette.ion : null,
              onPressed: () => ref.read(provider.notifier).togglePin().catchError((Object e) {
                if (e is ApiException && context.mounted) {
                  showAvaToast(context, describeApiError(l, e, origin: origin));
                }
              }),
            ),
            GlyphButton(glyph: AvaGlyphKind.trash, label: l.delete, onPressed: () => _delete(context)),
          ],
        ],
      ),
      body: async.when(
        skipLoadingOnReload: true,
        loading: () => Padding(
          padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
          child: Column(
            children: [
              Expanded(
                child: _Stage(sessionId: widget.sessionId, view: null, selected: null, onSelect: (_) {}),
              ),
            ],
          ),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
          child: StateNotice(
            kind: NoticeKind.error,
            title: l.sessionLoadFailed,
            body: e is ApiException ? describeApiError(l, e, origin: origin) : l.errGeneric,
            actionLabel: l.tryAgain,
            onAction: () => ref.invalidate(provider),
          ),
        ),
        data: (v) =>
            _Body(view: v, selected: _selected, onSelect: (id) => setState(() => _selected = id), origin: origin),
      ),
      bottom: view == null
          ? null
          : _Composer(
              sessionId: widget.sessionId,
              busy: view.pendingQuestion != null,
              nextIndex: buildInterview(view.detail.messages, pendingQuestion: view.pendingQuestion).length + 1,
            ),
    );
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

class _Body extends ConsumerWidget {
  const _Body({required this.view, required this.selected, required this.onSelect, required this.origin});
  final SessionView view;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final String origin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom > 0;
    return LayoutBuilder(
      builder: (context, c) {
        // Stage is pinned; it yields height to the keyboard while typing.
        final stageH = keyboard
            ? math.min(120.0, c.maxHeight * 0.3)
            : math.max(180.0, math.min(c.maxHeight * 0.42, c.maxWidth * 0.82));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: context.motion(AvaDurations.base),
              curve: AvaCurves.settle,
              height: stageH,
              child: _Stage(sessionId: view.detail.id, view: view, selected: selected, onSelect: onSelect),
            ),
            const HairlineDivider(),
            Expanded(
              child: _Reading(view: view, selected: selected, onSelect: onSelect, origin: origin),
            ),
          ],
        );
      },
    );
  }
}

class _StageImage extends ConsumerWidget {
  const _StageImage({required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(sessionImageProvider(sessionId));
    final ava = AvaTheme.of(context);
    return bytes.when(
      data: (b) => Hero(
        tag: 'plate-image-$sessionId',
        child: Image.memory(b, fit: BoxFit.fill, gaplessPlayback: true),
      ),
      loading: () => ColoredBox(color: ava.palette.sunken),
      error: (_, _) => ColoredBox(
        color: ava.palette.sunken,
        child: Center(child: AvaGlyph(AvaGlyphKind.library, color: ava.palette.textTertiary)),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({required this.sessionId, required this.view, required this.selected, required this.onSelect});
  final String sessionId;
  final SessionView? view;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final v = view;
    final img = v?.detail.image;
    final result = v?.current?.result;
    final regions = result == null
        ? <PlateAnnotation>[]
        : [...perceptionAnnotations(result), ...textAnnotations(result)];
    final orientation = switch (img?.orientation) {
      'portrait' => l.orientationPortrait,
      'square' => l.orientationSquare,
      _ => l.orientationLandscape,
    };
    return StageSurface(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s2, AvaSpace.s3, AvaSpace.s2),
        child: Viewfinder(
          active: true,
          inset: AvaSpace.s4,
          bracket: 14,
          child: Column(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  label: img == null ? null : l.stageSemantics(img.width, img.height),
                  child: FramedImage(
                    aspectRatio: img?.aspectRatio ?? 4 / 3,
                    image: _StageImage(sessionId: sessionId),
                    overlay: RegionOverlay(annotations: regions, selectedId: selected, onSelect: onSelect),
                  ),
                ),
              ),
              if (img != null) ...[
                const SizedBox(height: AvaSpace.s2),
                MetaStrip(
                  items: [
                    '${img.width}×${img.height}',
                    formatBytes(img.sizeBytes),
                    mimeToken(img.originalMimeType),
                    if (img.pageCount != null) '${img.pageCount} PP',
                    AvaTheme.of(context).text.microCase(orientation),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Reading extends ConsumerWidget {
  const _Reading({required this.view, required this.selected, required this.onSelect, required this.origin});
  final SessionView view;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final String origin;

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
      plate = Column(
        key: ValueKey('plate-${current.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlateView(
            analysis: current,
            plateNumber: view.detail.plateNumber,
            sequence: view.currentSequence,
            selectedId: selected,
            onSelect: onSelect,
            aspectRatio: view.detail.image.aspectRatio,
            image: Image(
              image: MemoryImage(ref.watch(sessionImageProvider(view.detail.id)).value ?? _transparent),
              fit: BoxFit.fill,
            ),
            onRerun: view.busy ? null : () => ctrl.run(kind),
          ),
        ],
      );
    }

    final entries = buildInterview(view.detail.messages, pendingQuestion: view.pendingQuestion);
    final failure = view.askFailure;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _KindTabs(
            value: kind,
            analysed: {for (final a in view.detail.analyses) a.kind},
            running: view.running,
            onSelect: (k) {
              onSelect(null);
              ctrl.select(k);
            },
          ),
        ),
        SliverPadding(
          padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s5, AvaSpace.s5, 0),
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
          padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s7, AvaSpace.s5, AvaSpace.s7),
          sliver: SliverList.list(
            children: [
              SectionLabel(l.sectionInterview, index: '§6'),
              const SizedBox(height: AvaSpace.s3),
              InterviewThread(entries: entries, onRetry: ctrl.ask, origin: origin),
              if (failure != null)
                _LocalFailure(
                  question: failure.$1,
                  error: failure.$2,
                  origin: origin,
                  onRetry: () => ctrl.ask(failure.$1),
                  index: entries.length + 1,
                ),
            ],
          ),
        ),
      ],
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

/// Describe / Read text / Document — instrument tabs with mono indices.
class _KindTabs extends StatelessWidget {
  const _KindTabs({required this.value, required this.analysed, required this.running, required this.onSelect});
  final AnalysisKind value;
  final Set<AnalysisKind> analysed;
  final AnalysisKind? running;
  final ValueChanged<AnalysisKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, k) in AnalysisKind.values.indexed)
              Expanded(
                child: AvaPressable(
                  key: ValueKey('kind-${k.wire}'),
                  onTap: () => onSelect(k),
                  selected: k == value,
                  semanticLabel: kindLabel(l, k),
                  excludeChildSemantics: true,
                  radius: 0,
                  child: AnimatedContainer(
                    duration: context.motion(AvaDurations.quick),
                    padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s3, AvaSpace.s2, AvaSpace.s3),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: k == value ? p.ion : const Color(0x00000000), width: 2),
                        left: i == 0 ? BorderSide.none : BorderSide(color: p.hairline),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(
                              '0${i + 1}',
                              style: ava.text.data.copyWith(color: k == value ? p.ion : p.textTertiary),
                            ),
                            const SizedBox(width: AvaSpace.s2),
                            if (running == k)
                              const IrisView(state: IrisState.analysing, size: 12)
                            else if (analysed.contains(k))
                              Container(width: 5, height: 5, color: p.lumen),
                          ],
                        ),
                        const SizedBox(height: AvaSpace.s1),
                        Text(
                          kindLabel(l, k),
                          style: ava.text.label.copyWith(color: k == value ? p.textPrimary : p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.sessionId, required this.busy, required this.nextIndex});
  final String sessionId;
  final bool busy;
  final int nextIndex;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _c = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send() {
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
    ref.read(sessionControllerProvider(widget.sessionId).notifier).ask(q);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s1, AvaSpace.s2, AvaSpace.s1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: AvaSpace.s2),
              child: Text(_error!, style: ava.text.small.copyWith(color: p.danger)),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ExcludeSemantics(
                child: Text(l.questionIndex(widget.nextIndex), style: ava.text.data.copyWith(color: p.ion)),
              ),
              const SizedBox(width: AvaSpace.s3),
              Expanded(
                child: Semantics(
                  label: l.composerHint,
                  child: TextField(
                    key: const ValueKey('composer'),
                    controller: _c,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: ava.text.body,
                    decoration: InputDecoration(
                      hintText: l.composerHint,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
              GlyphButton(
                glyph: AvaGlyphKind.send,
                label: l.composerSend,
                color: widget.busy ? p.textTertiary : p.ion,
                onPressed: widget.busy ? null : _send,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
