import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/primitives.dart';
import '../../data/models/models.dart';
import 'agent_controller.dart';

// ---- vocabulary -----------------------------------------------------------------

/// Human label for a tool, in the UI language. Unknown tools fall back to
/// "Using `name`" so a newer server never shows a blank row.
String agentToolLabel(AppLocalizations l, String name) => switch (name) {
  'read_text' => l.agentToolReadText,
  'extract_fields' => l.agentToolExtractFields,
  'describe_image' => l.agentToolDescribeImage,
  'zoom_and_read' => l.agentToolZoomAndRead,
  'measure_image' => l.agentToolMeasureImage,
  'search_archive' => l.agentToolSearchArchive,
  'get_session_text' => l.agentToolGetSessionText,
  'compare_documents' => l.agentToolCompareDocuments,
  'compute' => l.agentToolCompute,
  'set_tags' => l.agentToolSetTags,
  'rename_session' => l.agentToolRenameSession,
  _ => l.agentToolOther(name),
};

/// One-line, technical summary of a tool call's arguments (mono voice).
String? agentArgsSummary(String name, Json args) {
  String num2(Object? v) => v is num ? v.toStringAsFixed(2) : '$v';
  String clip(String s) => s.length > 96 ? '${s.substring(0, 95)}…' : s;
  final String? out = switch (name) {
    'zoom_and_read' => 'x ${num2(args['x'])} y ${num2(args['y'])} · ${num2(args['w'])}×${num2(args['h'])}',
    'search_archive' => args['query'] == null ? null : '“${args['query']}”',
    'get_session_text' || 'compare_documents' => switch (args['session_id']?.toString()) {
      null => null,
      final id => '#${id.length > 8 ? id.substring(0, 8) : id}',
    },
    'compute' => '${args['operation'] ?? '?'}(${(args['values'] is List ? args['values'] as List : const []).join(', ')})',
    'set_tags' => (args['tags'] is List ? args['tags'] as List : const []).map((t) => '#$t').join(' '),
    'rename_session' => args['title'] == null ? null : '“${args['title']}”',
    _ => args.isEmpty ? null : args.entries.map((e) => '${e.key}=${e.value}').join(' · '),
  };
  return out == null || out.isEmpty ? null : clip(out);
}

/// `0.8 s` — technical durations, Western digits in both locales.
String formatSeconds(int ms) => '${(ms / 1000).toStringAsFixed(ms < 100 ? 2 : 1)} s';

List<String> agentPermissionLabels(AppLocalizations l, Iterable<String> permissions) => [
  for (final p in permissions)
    switch (p) {
      AgentPermission.read => l.agentPermRead,
      AgentPermission.analyze => l.agentPermAnalyze,
      AgentPermission.write => l.agentPermWrite,
      _ => p,
    },
];

String agentRunStatusLabel(AppLocalizations l, AgentRunStatus s) => switch (s) {
  AgentRunStatus.running => l.agentRunRunning,
  AgentRunStatus.completed => l.agentRunCompleted,
  AgentRunStatus.stepLimit => l.agentRunStepLimit,
  AgentRunStatus.failed => l.agentRunFailed,
};

TextAlign _startAlign(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl ? TextAlign.right : TextAlign.left;

// ---- the trace -------------------------------------------------------------------

/// The agent's work as a lens-detent scale: a vertical rail in the interview
/// margin with one detent tick per tool call (Lumen = machine perception).
/// A tick opening a new model turn is a major (longer) tick. The in-flight
/// call carries a tiny analysing iris; a failed one turns danger.
///
/// Reduced motion: a static list (rows appear without the focus pull and the
/// iris is a still glyph).
class AgentTrace extends StatelessWidget {
  const AgentTrace({super.key, required this.steps, required this.running, this.durationMs, this.toolCount});

  final List<TraceStep> steps;

  /// The run is in flight; when no tool is running the trace ends with a
  /// "waiting for the model" detent.
  final bool running;
  final int? durationMs;
  final int? toolCount;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final waiting = running && !steps.any((s) => s.status == TraceStatus.running);
    final count = toolCount ?? steps.length;
    final meta = [
      ava.text.microCase(l.agentToolsCount(count)),
      if (durationMs != null) formatSeconds(durationMs!),
    ].join(' · ');

    final rows = <Widget>[];
    for (final (i, s) in steps.indexed) {
      final major = i == 0 || steps[i - 1].step != s.step;
      final last = i == steps.length - 1 && !waiting;
      rows.add(
        _Appear(
          key: ValueKey('trace-${s.id}'),
          child: _TraceRow(index: i + 1, step: s, major: major, last: last, live: last && running),
        ),
      );
    }
    if (waiting) rows.add(const _Appear(key: ValueKey('trace-waiting'), child: _WaitingRow()));

    return Column(
      key: const ValueKey('agent-trace'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          label: '${l.agentTraceTitle}, ${l.agentToolsCount(count)}',
          excludeSemantics: true,
          child: Row(
            children: [
              SizedBox(
                width: kInterviewMargin,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AvaGlyph(AvaGlyphKind.trace, size: 16, color: p.lumen),
                ),
              ),
              Text(ava.text.microCase(l.agentTraceTitle), style: ava.text.micro.copyWith(color: p.lumen)),
              const SizedBox(width: AvaSpace.s3),
              const Expanded(child: HairlineDivider()),
              const SizedBox(width: AvaSpace.s3),
              Text(meta, style: ava.text.data.copyWith(color: p.textTertiary)),
            ],
          ),
        ),
        const SizedBox(height: AvaSpace.s2),
        ...rows,
        const SizedBox(height: AvaSpace.s3),
      ],
    );
  }
}

/// Focus-pull entrance for a new detent; nothing in reduced motion.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AvaDurations.base,
      curve: AvaCurves.focus,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 4), child: child),
      ),
      child: child,
    );
  }
}

const double _railX = 8;
const double _tickY = 10;

class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.rtl,
    required this.rail,
    required this.tick,
    required this.major,
    required this.last,
    required this.drawTick,
    required this.hollow,
  });

  final bool rtl;
  final Color rail;
  final Color tick;
  final bool major;
  final bool last;
  final bool drawTick;
  final bool hollow;

  @override
  void paint(Canvas canvas, Size size) {
    final x = rtl ? size.width - _railX : _railX;
    final line = Paint()
      ..color = rail
      ..strokeWidth = 1;
    canvas.drawLine(Offset(x, 0), Offset(x, last ? _tickY : size.height), line);
    if (!drawTick) return;
    final half = major ? 6.0 : 4.0;
    canvas.drawLine(
      Offset(x - half, _tickY),
      Offset(x + half, _tickY),
      Paint()
        ..color = tick
        ..strokeWidth = 1.5,
    );
    final node = Rect.fromCenter(center: Offset(x, _tickY), width: 5, height: 5);
    canvas.drawRect(
      node,
      Paint()
        ..color = tick
        ..style = hollow ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = 1.25,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.rtl != rtl ||
      old.rail != rail ||
      old.tick != tick ||
      old.major != major ||
      old.last != last ||
      old.drawTick != drawTick ||
      old.hollow != hollow;
}

class _TraceRow extends StatelessWidget {
  const _TraceRow({required this.index, required this.step, required this.major, required this.last, required this.live});

  final int index;
  final TraceStep step;
  final bool major;
  final bool last;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final label = agentToolLabel(l, step.name);
    final args = agentArgsSummary(step.name, step.arguments);
    final mono = args == null ? step.name : '${step.name} · $args';
    final duration = step.durationMs == null ? null : formatSeconds(step.durationMs!);
    final (Color tick, String status) = switch (step.status) {
      TraceStatus.running => (p.lumen, l.agentStatusRunning),
      TraceStatus.done => (p.lumen, l.agentStatusDone),
      TraceStatus.error => (p.danger, l.agentStatusError),
    };
    final spoken = [
      status,
      if (step.durationMs != null) l.agentSeconds((step.durationMs! / 1000).toStringAsFixed(step.durationMs! < 100 ? 2 : 1)),
      if (step.status == TraceStatus.error && (step.errorMessage?.isNotEmpty ?? false)) step.errorMessage!,
    ].join(ava.text.isArabic ? '، ' : ', ');

    final preview = step.preview?.replaceAll(RegExp(r'\s+'), ' ').trim();

    return Semantics(
      key: ValueKey('trace-step-${step.id}'),
      container: true,
      liveRegion: live,
      label: l.agentStepSemantics(index, label, spoken),
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: kInterviewMargin,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RailPainter(
                        rtl: rtl,
                        rail: step.status == TraceStatus.running ? p.hairline : p.lumen.withValues(alpha: 0.45),
                        tick: tick,
                        major: major,
                        last: last,
                        drawTick: step.status != TraceStatus.running,
                        hollow: step.status == TraceStatus.error,
                      ),
                    ),
                  ),
                  if (step.status == TraceStatus.running)
                    const PositionedDirectional(
                      start: _railX - 7,
                      top: _tickY - 7,
                      child: IrisView(state: IrisState.analysing, size: 14),
                    ),
                  PositionedDirectional(
                    start: 20,
                    top: _tickY - 8,
                    child: Text(
                      index.toString().padLeft(2, '0'),
                      textDirection: TextDirection.ltr,
                      style: ava.text.data.copyWith(
                        fontSize: 10.5,
                        color: step.status == TraceStatus.error ? p.danger : p.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: ava.text.label.copyWith(
                              color: step.status == TraceStatus.error ? p.textSecondary : p.textPrimary,
                            ),
                          ),
                        ),
                        if (step.duplicate) ...[
                          const SizedBox(width: AvaSpace.s2),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(top: 2),
                            child: Text(
                              ava.text.microCase(l.agentDuplicate),
                              style: ava.text.micro.copyWith(color: p.textTertiary),
                            ),
                          ),
                        ],
                        const SizedBox(width: AvaSpace.s3),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(top: 2),
                          child: step.status == TraceStatus.running
                              ? Text(
                                  ava.text.microCase(l.agentStatusRunning),
                                  style: ava.text.micro.copyWith(color: p.lumen),
                                )
                              : Text(
                                  duration ?? '—',
                                  textDirection: TextDirection.ltr,
                                  style: ava.text.data.copyWith(color: p.textTertiary),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mono,
                      textDirection: dataDirection(mono),
                      textAlign: _startAlign(context),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ava.text.data.copyWith(fontSize: 11, color: p.textTertiary),
                    ),
                    if (step.status == TraceStatus.done && preview != null && preview.isNotEmpty) ...[
                      const SizedBox(height: AvaSpace.s1),
                      Text(
                        preview,
                        textDirection: directionFor(detectLanguage(preview)),
                        textAlign: _startAlign(context),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ava.text.small.copyWith(color: p.textSecondary),
                      ),
                    ],
                    if (step.status == TraceStatus.error) ...[
                      const SizedBox(height: AvaSpace.s1),
                      if (step.errorMessage?.isNotEmpty ?? false)
                        Text(step.errorMessage!, style: ava.text.small.copyWith(color: p.danger)),
                      if (step.errorCode != null)
                        Text(
                          step.errorCode!,
                          textDirection: TextDirection.ltr,
                          textAlign: _startAlign(context),
                          style: ava.text.data.copyWith(fontSize: 11, color: p.danger.withValues(alpha: 0.8)),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitingRow extends StatelessWidget {
  const _WaitingRow();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Semantics(
      key: const ValueKey('trace-waiting-model'),
      liveRegion: true,
      container: true,
      label: l.agentWaitingModel,
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: kInterviewMargin,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RailPainter(
                        rtl: rtl,
                        rail: p.hairline,
                        tick: p.lumen,
                        major: false,
                        last: true,
                        drawTick: false,
                        hollow: false,
                      ),
                    ),
                  ),
                  const PositionedDirectional(
                    start: _railX - 7,
                    top: _tickY - 7,
                    child: IrisView(state: IrisState.analysing, size: 14),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s2),
                child: Text(l.agentWaitingModel, style: ava.text.label.copyWith(color: p.textSecondary)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- provenance ----------------------------------------------------------------

/// `[AGENT] · MODEL · 3 TOOLS · 4.2 s` in the machine voice (Iris violet).
class AgentStamp extends StatelessWidget {
  const AgentStamp({super.key, this.run, this.provider});

  /// The run, when known (tool count and duration come from it).
  final AgentRun? run;

  /// Fallback provenance from the stored message.
  final ProviderRef? provider;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final r = run;
    final model = r?.model ?? provider?.model ?? r?.provider ?? provider?.provider ?? '';
    final mode = r?.mode ?? provider?.mode ?? ProviderMode.live;
    final tools = r == null ? null : l.agentToolsCount(r.toolCallCount);
    final parts = <String>[
      if (model.isNotEmpty && model != Message.agentProvider) model.toUpperCase(),
      ?(tools == null ? null : ava.text.microCase(tools)),
      if (r?.durationMs != null) formatSeconds(r!.durationMs!),
    ];
    final word = ava.text.microCase(l.agentStamp);
    return Semantics(
      label: l.agentStampSemantics(model, tools ?? ''),
      child: ExcludeSemantics(
        child: Wrap(
          key: const ValueKey('agent-stamp'),
          spacing: 6,
          runSpacing: AvaSpace.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: p.iris, width: 1.25),
                borderRadius: BorderRadius.circular(AvaRadius.instrument),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AvaGlyph(AvaGlyphKind.agent, size: 12, color: p.iris, strokeWidth: 2),
                  const SizedBox(width: AvaSpace.s1),
                  Text(
                    word,
                    style: (ava.text.isArabic ? ava.text.micro : ava.text.data.copyWith(letterSpacing: 1.4, fontSize: 11))
                        .copyWith(color: p.iris, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            for (final part in parts) ...[
              Text('·', style: ava.text.data.copyWith(color: p.textTertiary)),
              Text(part, textDirection: directionFor(detectLanguage(part)), style: ava.text.data.copyWith(color: p.iris)),
            ],
            ProvenanceStamp(mode: mode),
          ],
        ),
      ),
    );
  }
}

/// Under an agent answer: the stamp, a step-limit note and the log action.
class AgentAnswerFooter extends StatelessWidget {
  const AgentAnswerFooter({super.key, required this.run, required this.provider, required this.onOpenLog});

  final AgentRun? run;
  final ProviderRef? provider;
  final VoidCallback? onOpenLog;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AgentStamp(run: run, provider: provider),
        if (run?.status == AgentRunStatus.stepLimit) ...[
          const SizedBox(height: AvaSpace.s2),
          Text(l.agentStepLimit, style: ava.text.small.copyWith(color: ava.palette.warning)),
        ],
        if (onOpenLog != null) ...[
          const SizedBox(height: AvaSpace.s1),
          AvaButton.quiet(
            key: const ValueKey('agent-log'),
            label: l.agentLog,
            glyph: AvaGlyphKind.trace,
            onPressed: onOpenLog,
          ),
        ],
      ],
    );
  }
}

/// `AGENT · READ · ANALYZE · CHANGE` under the task; `write` is flagged.
class AgentPermissionsLine extends StatelessWidget {
  AgentPermissionsLine({super.key, required List<String> permissions}) : permissions = _ordered(permissions);
  final List<String> permissions;

  /// Least to most powerful, whatever order the server listed them in.
  static List<String> _ordered(List<String> p) {
    const rank = [AgentPermission.read, AgentPermission.analyze, AgentPermission.write];
    int r(String x) => rank.contains(x) ? rank.indexOf(x) : rank.length;
    return [...p]..sort((a, b) => r(a).compareTo(r(b)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final labels = agentPermissionLabels(l, permissions);
    final style = ava.text.micro.copyWith(color: p.textTertiary);
    return Semantics(
      label: l.agentPermissionsSemantics(labels.join(', ')),
      excludeSemantics: true,
      child: Wrap(
        spacing: AvaSpace.s2,
        runSpacing: AvaSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AvaGlyph(AvaGlyphKind.agent, size: 13, color: p.textTertiary),
          Text(ava.text.microCase(l.modeAgent), style: style),
          for (final (i, perm) in permissions.indexed) ...[
            Text('·', style: style),
            Text(
              ava.text.microCase(labels[i]),
              style: perm == AgentPermission.write ? style.copyWith(color: p.warning) : style,
            ),
          ],
        ],
      ),
    );
  }
}

// ---- live entry --------------------------------------------------------------------

/// The run in flight (or just failed), printed as the next interview entry:
/// task in the human voice, the trace, then the machine answer.
class AgentLiveEntry extends StatelessWidget {
  const AgentLiveEntry({
    super.key,
    required this.view,
    required this.index,
    required this.origin,
    required this.onCancel,
    required this.onRetry,
    required this.onOpenLog,
  });

  final AgentRunView view;
  final int index;
  final String origin;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback? onOpenLog;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final task = view.task ?? '';
    final qLang = detectLanguage(task);
    final qType = ava.forContent(qLang);
    final run = view.run;
    final permissions =
        run?.permissions ??
        [AgentPermission.read, AgentPermission.analyze, if (view.runAllowWrite) AgentPermission.write];

    final Widget answer;
    final Widget mark;
    switch (view.phase) {
      case AgentPhase.running:
      case AgentPhase.idle:
        mark = const IrisView(key: ValueKey('agent-iris'), state: IrisState.analysing, size: 18);
        answer = Align(
          alignment: AlignmentDirectional.centerStart,
          child: AvaButton.quiet(
            key: const ValueKey('agent-cancel'),
            label: l.agentStopShort,
            glyph: AvaGlyphKind.stop,
            semanticHint: l.agentStop,
            onPressed: onCancel,
          ),
        );
      case AgentPhase.done:
        final msg = view.answer;
        final content = msg?.content ?? run?.answer ?? '';
        final aLang = detectLanguage(content);
        mark = IrisGlyph(size: 16, color: p.iris);
        answer = Semantics(
          container: true,
          label: l.answerSemantics(index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(content, textDirection: directionFor(aLang), style: ava.forContent(aLang).bodyL),
              const SizedBox(height: AvaSpace.s3),
              AgentAnswerFooter(run: run, provider: msg?.provider, onOpenLog: onOpenLog),
            ],
          ),
        );
      case AgentPhase.failed:
        final f = view.runFailure;
        final reason = f != null
            ? (f.message.trim().isNotEmpty
                  ? f.message
                  : describeApiError(l, ApiException(code: f.apiCode, message: ''), origin: origin))
            : describeApiError(l, view.failure!, origin: origin);
        final requestId = view.failure?.requestId;
        mark = IrisGlyph(size: 16, color: p.danger);
        answer = Container(
          key: const ValueKey('agent-failed'),
          decoration: BoxDecoration(
            border: BorderDirectional(start: BorderSide(color: p.danger, width: 2)),
          ),
          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(l.agentFailed(reason), style: ava.text.body.copyWith(color: p.danger)),
              ),
              if (requestId != null) Text(l.requestId(requestId), style: ava.text.data.copyWith(color: p.textTertiary)),
              const SizedBox(height: AvaSpace.s2),
              Wrap(
                spacing: AvaSpace.s4,
                children: [
                  AvaButton.quiet(
                    key: const ValueKey('agent-retry'),
                    label: l.retry,
                    glyph: AvaGlyphKind.retry,
                    onPressed: onRetry,
                  ),
                  if (onOpenLog != null)
                    AvaButton.quiet(
                      key: const ValueKey('agent-log'),
                      label: l.agentLog,
                      glyph: AvaGlyphKind.trace,
                      onPressed: onOpenLog,
                    ),
                ],
              ),
            ],
          ),
        );
    }

    final showTrace = view.steps.isNotEmpty || view.running;
    return Container(
      key: const ValueKey('agent-live'),
      padding: const EdgeInsetsDirectional.only(top: AvaSpace.s5, bottom: AvaSpace.s5),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: l.questionSemantics(index, task),
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: kInterviewMargin,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 10),
                    child: Text(l.questionIndex(index), style: ava.text.data.copyWith(color: p.ion)),
                  ),
                ),
                Expanded(
                  child: Text(
                    task,
                    textDirection: directionFor(qLang),
                    style: qType.displayM.copyWith(fontSize: qType.displayM.fontSize! * 0.82),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: kInterviewMargin, top: AvaSpace.s2),
            child: AgentPermissionsLine(permissions: permissions),
          ),
          const SizedBox(height: AvaSpace.s4),
          if (showTrace)
            AgentTrace(
              steps: view.steps,
              running: view.running,
              durationMs: view.running ? null : run?.durationMs,
              toolCount: view.running ? null : run?.toolCallCount,
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: kInterviewMargin,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(top: 4),
                  child: Align(alignment: AlignmentDirectional.topStart, child: mark),
                ),
              ),
              Expanded(child: answer),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- execution log ---------------------------------------------------------------

/// Opens the execution log of one run. [load] resolves the run detail, or
/// `null` when no run is stored for the answer.
Future<void> showExecutionLog(BuildContext context, {required Future<AgentRunDetail?> Function() load}) {
  final l = context.l10n;
  return showAvaSheet<void>(context, semanticLabel: l.agentLog, builder: (_) => _ExecutionLogSheet(load: load));
}

class _ExecutionLogSheet extends StatefulWidget {
  const _ExecutionLogSheet({required this.load});
  final Future<AgentRunDetail?> Function() load;

  @override
  State<_ExecutionLogSheet> createState() => _ExecutionLogSheetState();
}

class _ExecutionLogSheetState extends State<_ExecutionLogSheet> {
  late Future<AgentRunDetail?> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Column(
      key: const ValueKey('execution-log'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s3, AvaSpace.s2, AvaSpace.s2),
          child: Row(
            children: [
              AvaGlyph(AvaGlyphKind.trace, size: 18, color: p.lumen),
              const SizedBox(width: AvaSpace.s3),
              Expanded(
                child: Semantics(header: true, child: Text(l.agentLog, style: ava.text.displayM)),
              ),
              GlyphButton(glyph: AvaGlyphKind.close, label: l.close, onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        const HairlineDivider(),
        Flexible(
          child: FutureBuilder<AgentRunDetail?>(
            future: _future,
            builder: (context, snap) {
              Widget body;
              if (snap.connectionState != ConnectionState.done) {
                body = StateNotice(kind: NoticeKind.loading, compact: true, title: l.agentLogLoading);
              } else if (snap.hasError) {
                final e = snap.error;
                body = StateNotice(
                  kind: NoticeKind.error,
                  compact: true,
                  title: l.agentLogFailed,
                  body: e is ApiException ? describeApiError(l, e, origin: '') : null,
                  actionLabel: l.tryAgain,
                  onAction: () => setState(() => _future = widget.load()),
                );
              } else if (snap.data == null) {
                body = StateNotice(kind: NoticeKind.empty, compact: true, title: l.agentLogMissing);
              } else {
                return _LogBody(detail: snap.data!);
              }
              return Padding(padding: const EdgeInsetsDirectional.all(AvaSpace.s5), child: body);
            },
          ),
        ),
      ],
    );
  }
}

class _LogBody extends StatelessWidget {
  const _LogBody({required this.detail});
  final AgentRunDetail detail;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final r = detail.run;
    final tLang = detectLanguage(r.task);
    final facts = <(String, String)>[
      (l.agentLogStatus, agentRunStatusLabel(l, r.status)),
      (l.agentLogModel, r.model ?? r.provider),
      (l.agentLogPermissions, agentPermissionLabels(l, r.permissions).join(' · ')),
      (l.agentLogSteps, '${r.stepCount} · ${l.agentToolsCount(r.toolCallCount)}'),
      if (r.durationMs != null) (l.agentLogDuration, formatSeconds(r.durationMs!)),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s4, AvaSpace.s5, AvaSpace.s6),
      children: [
        Text(ava.text.microCase(l.agentLogTask), style: ava.text.micro.copyWith(color: p.textTertiary)),
        const SizedBox(height: AvaSpace.s1),
        Text(r.task, textDirection: directionFor(tLang), style: ava.forContent(tLang).title),
        const SizedBox(height: AvaSpace.s4),
        Wrap(
          runSpacing: AvaSpace.s3,
          children: [
            for (final (k, v) in facts)
              FractionallySizedBox(
                widthFactor: 0.5,
                child: Semantics(
                  label: '$k: $v',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ava.text.microCase(k), style: ava.text.micro.copyWith(color: p.textTertiary)),
                      const SizedBox(height: 2),
                      Text(
                        v,
                        textDirection: dataDirection(v),
                        style: ava.text.data.copyWith(color: p.textPrimary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (r.error != null) ...[
          const SizedBox(height: AvaSpace.s3),
          Text('${r.error!.code} · ${r.error!.message}', style: ava.text.small.copyWith(color: p.danger)),
        ],
        const SizedBox(height: AvaSpace.s5),
        AgentTrace(
          steps: TraceStep.fromLog(detail.steps),
          running: false,
          durationMs: r.durationMs,
          toolCount: r.toolCallCount,
        ),
        const SizedBox(height: AvaSpace.s3),
        SectionLabel(l.agentLogEntries, trailing: Text('${detail.steps.length}', style: ava.text.data)),
        const SizedBox(height: AvaSpace.s2),
        for (final s in detail.steps) _LogRow(step: s),
      ],
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.step});
  final AgentStep step;

  static const _encoder = JsonEncoder.withIndent('  ');

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final type = switch (step.type) {
      'model_reply' => l.agentLogModelReply,
      'tool_call' => l.agentLogToolCall,
      'tool_result' => l.agentLogToolResult,
      'tool_error' => l.agentLogToolError,
      'final' => l.agentLogFinal,
      'error' => l.agentLogError,
      _ => step.type,
    };
    final failed = step.type == 'tool_error' || step.type == 'error';
    var json = step.data.isEmpty ? '' : _encoder.convert(step.data);
    if (json.length > 1600) json = '${json.substring(0, 1600)}\n…';
    final head = [
      '#${step.seq.toString().padLeft(2, '0')}',
      'S${step.step}',
      ?step.tool,
      if (step.durationMs != null) formatSeconds(step.durationMs!),
    ].join('  ');
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AvaSpace.s3,
            runSpacing: AvaSpace.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                ava.text.microCase(type),
                style: ava.text.micro.copyWith(color: failed ? p.danger : p.textPrimary),
              ),
              Text(head, textDirection: TextDirection.ltr, style: ava.text.data.copyWith(color: p.textTertiary)),
            ],
          ),
          if (json.isNotEmpty) ...[
            const SizedBox(height: AvaSpace.s2),
            Container(
              decoration: BoxDecoration(
                color: p.sunken,
                border: BorderDirectional(start: BorderSide(color: failed ? p.danger : p.hairline, width: 2)),
              ),
              padding: const EdgeInsetsDirectional.all(AvaSpace.s2),
              child: SelectableText(
                json,
                textDirection: TextDirection.ltr,
                style: ava.text.data.copyWith(fontSize: 11, color: p.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a screen reader should hear when the run changes, or `null`.
String? agentAnnouncement(AppLocalizations l, AgentRunView? prev, AgentRunView next, {required String origin}) {
  if (next.running && !(prev?.running ?? false)) return l.agentStarted(next.task ?? '');
  if (prev != null && next.running) {
    if (next.steps.length > prev.steps.length) {
      final s = next.steps.last;
      return l.agentStepSemantics(next.steps.length, agentToolLabel(l, s.name), l.agentStatusRunning);
    }
    for (final (i, s) in next.steps.indexed) {
      if (i < prev.steps.length && prev.steps[i].status != s.status) {
        final status = s.status == TraceStatus.error ? l.agentStatusError : l.agentStatusDone;
        return l.agentStepSemantics(i + 1, agentToolLabel(l, s.name), status);
      }
    }
    return null;
  }
  if (prev?.phase == next.phase) return null;
  return switch (next.phase) {
    AgentPhase.done => l.agentAnswerReady,
    AgentPhase.failed => l.agentFailed(
      next.runFailure?.message.isNotEmpty ?? false
          ? next.runFailure!.message
          : (next.failure == null ? l.errGeneric : describeApiError(l, next.failure!, origin: origin)),
    ),
    AgentPhase.idle when prev?.running ?? false => l.agentStopped,
    _ => null,
  };
}
