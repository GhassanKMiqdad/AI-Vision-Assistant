import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../settings/settings_controller.dart';
import 'session_controller.dart';

enum ComposerMode { ask, agent }

enum TraceStatus { running, done, error }

/// One tool call on the live trace (a detent on the timeline).
class TraceStep {
  const TraceStep({
    required this.id,
    required this.step,
    required this.name,
    required this.arguments,
    this.status = TraceStatus.running,
    this.preview,
    this.duplicate = false,
    this.durationMs,
    this.errorCode,
    this.errorMessage,
  });

  final String id;

  /// Model turn that requested the call.
  final int step;
  final String name;
  final Json arguments;
  final TraceStatus status;
  final String? preview;
  final bool duplicate;
  final int? durationMs;
  final String? errorCode;
  final String? errorMessage;

  TraceStep resolve(AgentToolResult r) => TraceStep(
    id: id,
    step: step,
    name: name,
    arguments: arguments,
    status: TraceStatus.done,
    preview: r.preview,
    duplicate: r.duplicate,
    durationMs: r.durationMs,
  );

  TraceStep fail(AgentToolError e) => TraceStep(
    id: id,
    step: step,
    name: name,
    arguments: arguments,
    status: TraceStatus.error,
    durationMs: e.durationMs,
    errorCode: e.code,
    errorMessage: e.message,
  );

  /// Rebuilds the trace from a stored execution log (past runs).
  static List<TraceStep> fromLog(List<AgentStep> log) {
    final out = <String, TraceStep>{};
    for (final s in log) {
      final d = s.data;
      final id = d['id']?.toString() ?? 'seq-${s.seq}';
      switch (s.type) {
        case 'tool_call':
          out[id] = TraceStep(
            id: id,
            step: s.step,
            name: (d['name'] as String?) ?? s.tool ?? '',
            arguments: d['arguments'] is Map ? asJson(d['arguments']) : const {},
          );
        case 'tool_result':
          final prev = out[id];
          if (prev != null) {
            out[id] = prev.resolve(
              AgentToolResult(
                step: s.step,
                id: id,
                name: prev.name,
                preview: (d['observation'] ?? d['preview'] ?? '').toString(),
                duplicate: d['duplicate'] == true,
                durationMs: s.durationMs,
              ),
            );
          }
        case 'tool_error':
          final prev = out[id];
          if (prev != null) {
            out[id] = prev.fail(
              AgentToolError(
                step: s.step,
                id: id,
                name: prev.name,
                code: (d['code'] as String?) ?? 'unknown',
                message: (d['message'] as String?) ?? '',
                durationMs: s.durationMs,
              ),
            );
          }
      }
    }
    return out.values.toList(growable: false);
  }
}

enum AgentPhase { idle, running, done, failed }

/// Live state of the most recent agent run on a session.
class AgentRunView {
  const AgentRunView({
    this.mode = ComposerMode.ask,
    this.allowWrite = false,
    this.phase = AgentPhase.idle,
    this.task,
    this.runAllowWrite = false,
    this.run,
    this.userMessageId,
    this.steps = const [],
    this.modelTurns = 0,
    this.answer,
    this.failure,
    this.runFailure,
  });

  final ComposerMode mode;

  /// "Allow changes (tags & title)": off by default, per run.
  final bool allowWrite;

  final AgentPhase phase;
  final String? task;

  /// `allow_write` the in-flight/last run was started with.
  final bool runAllowWrite;
  final AgentRun? run;
  final String? userMessageId;
  final List<TraceStep> steps;

  /// Completed model turns (`model_reply` events).
  final int modelTurns;
  final Message? answer;

  /// Transport failure (no terminal event): never reached / lost the server.
  final ApiException? failure;

  /// Stored failure (`error` event): `(code, message)`.
  final AgentError? runFailure;

  bool get running => phase == AgentPhase.running;

  /// True while a tool call is executing; otherwise a running agent is
  /// waiting for its model.
  bool get toolRunning => steps.any((s) => s.status == TraceStatus.running);

  AgentRunView copyWith({
    ComposerMode? mode,
    bool? allowWrite,
    AgentPhase? phase,
    String? Function()? task,
    bool? runAllowWrite,
    AgentRun? Function()? run,
    String? Function()? userMessageId,
    List<TraceStep>? steps,
    int? modelTurns,
    Message? Function()? answer,
    ApiException? Function()? failure,
    AgentError? Function()? runFailure,
  }) => AgentRunView(
    mode: mode ?? this.mode,
    allowWrite: allowWrite ?? this.allowWrite,
    phase: phase ?? this.phase,
    task: task == null ? this.task : task(),
    runAllowWrite: runAllowWrite ?? this.runAllowWrite,
    run: run == null ? this.run : run(),
    userMessageId: userMessageId == null ? this.userMessageId : userMessageId(),
    steps: steps ?? this.steps,
    modelTurns: modelTurns ?? this.modelTurns,
    answer: answer == null ? this.answer : answer(),
    failure: failure == null ? this.failure : failure(),
    runFailure: runFailure == null ? this.runFailure : runFailure(),
  );
}

class AgentController extends Notifier<AgentRunView> {
  AgentController(this.sessionId);
  final String sessionId;

  CancelToken? _cancel;
  StreamSubscription<AgentEvent>? _sub;

  /// Answer language of the last run (reused by [retry]).
  AvaLanguage? _language;

  @override
  AgentRunView build() {
    ref.onDispose(_teardown);
    return const AgentRunView();
  }

  void setMode(ComposerMode mode) => state = state.copyWith(mode: mode);

  void setAllowWrite(bool value) => state = state.copyWith(allowWrite: value);

  /// Starts a run. Returns immediately; progress arrives as state updates.
  void start(String task, {bool? allowWrite, AvaLanguage? language}) {
    final t = task.trim();
    if (t.isEmpty || state.running) return;
    final write = allowWrite ?? state.allowWrite;
    if (language != null) _language = language;
    _teardown();
    final cancel = _cancel = CancelToken();
    state = state.copyWith(
      phase: AgentPhase.running,
      task: () => t,
      runAllowWrite: write,
      run: () => null,
      userMessageId: () => null,
      steps: const [],
      modelTurns: 0,
      answer: () => null,
      failure: () => null,
      runFailure: () => null,
    );
    final stream = ref
        .read(agentRepositoryProvider)
        .run(
          sessionId,
          task: t,
          language: language ?? _language ?? ref.read(settingsProvider).language,
          allowWrite: write,
          cancelToken: cancel,
        );
    _sub = stream.listen(
      _onEvent,
      onError: (Object e) {
        if (cancel.isCancelled) return;
        final error = e is ApiException ? e : ApiException(code: ApiErrorCode.unknown, message: e.toString());
        state = state.copyWith(phase: AgentPhase.failed, failure: () => error, steps: _interrupt(error.code.wire));
        _afterRun(started: state.run != null);
      },
      onDone: () {
        // A quiet end without a terminal event only happens on cancel.
        if (state.running && !cancel.isCancelled) {
          state = state.copyWith(
            phase: AgentPhase.failed,
            failure: () => const ApiException(code: ApiErrorCode.connectionLost, message: 'connection lost'),
            steps: _interrupt(ApiErrorCode.connectionLost.wire),
          );
        }
      },
      cancelOnError: true,
    );
  }

  /// Retries the last task with the same permissions.
  void retry() {
    final t = state.task;
    if (t != null) start(t, allowWrite: state.runAllowWrite);
  }

  /// Cancels the run in flight: closes the stream (the server records the
  /// run as cancelled) and returns to the composer.
  void cancel() {
    if (!state.running) return;
    final started = state.run != null;
    _teardown();
    state = state.copyWith(phase: AgentPhase.idle);
    // The task was stored as a message once the run started.
    if (started) unawaited(ref.read(sessionControllerProvider(sessionId).notifier).reload());
  }

  /// Hides a finished/failed run once the interview shows it.
  void dismiss() {
    if (state.running) return;
    state = state.copyWith(phase: AgentPhase.idle);
  }

  void _onEvent(AgentEvent e) {
    switch (e) {
      case AgentRunStarted(:final run, :final userMessage):
        state = state.copyWith(run: () => run, userMessageId: () => userMessage?.id ?? run.userMessageId);
      case AgentModelReply():
        state = state.copyWith(modelTurns: state.modelTurns + 1);
      case AgentToolCall(:final id, :final step, :final name, :final arguments):
        state = state.copyWith(
          steps: [
            ...state.steps,
            TraceStep(id: id, step: step, name: name, arguments: arguments),
          ],
        );
      case AgentToolResult():
        state = state.copyWith(steps: [for (final s in state.steps) s.id == e.id ? s.resolve(e) : s]);
      case AgentToolError():
        state = state.copyWith(steps: [for (final s in state.steps) s.id == e.id ? s.fail(e) : s]);
      case AgentFinal(:final run, :final assistantMessage):
        state = state.copyWith(phase: AgentPhase.done, run: () => run, answer: () => assistantMessage);
        _afterRun(started: true);
      case AgentRunFailed(:final run, :final assistantMessage, :final code, :final message):
        state = state.copyWith(
          phase: AgentPhase.failed,
          run: () => run,
          answer: () => assistantMessage,
          runFailure: () => AgentError(code: code, message: message),
          steps: _interrupt(code),
        );
        _afterRun(started: true);
    }
  }

  /// Tools may have added analyses, tags or a title: re-read the session and
  /// the run list (for stamps on past answers).
  void _afterRun({required bool started}) {
    if (!started) return;
    unawaited(ref.read(sessionControllerProvider(sessionId).notifier).reload());
    ref.invalidate(agentRunsProvider(sessionId));
  }

  /// Calls still marked running when the stream broke never finished.
  List<TraceStep> _interrupt(String code) => [
    for (final s in state.steps)
      s.status == TraceStatus.running
          ? s.fail(AgentToolError(step: s.step, id: s.id, name: s.name, code: code, message: '', durationMs: null))
          : s,
  ];

  void _teardown() {
    _cancel?.cancel('cancelled by user');
    _cancel = null;
    _sub?.cancel();
    _sub = null;
  }
}

final agentControllerProvider = NotifierProvider.autoDispose.family<AgentController, AgentRunView, String>(
  AgentController.new,
);

/// Recent runs of a session, used to stamp and open the log of past agent
/// answers. Empty when the list cannot be read.
final agentRunsProvider = FutureProvider.autoDispose.family<List<AgentRun>, String>((ref, sessionId) async {
  try {
    return await ref.watch(agentRepositoryProvider).list(sessionId);
  } on Object {
    return const [];
  }
});

/// Whether the run must be printed as a live entry: while it runs, and after
/// it ends until the re-read session contains its stored answer (from then
/// on the interview prints it like any other exchange).
bool agentIsLive(AgentRunView agent, SessionDetail detail) {
  if (agent.phase == AgentPhase.idle) return false;
  if (agent.running) return true;
  final answerId = agent.answer?.id;
  if (answerId != null && detail.messages.any((m) => m.id == answerId)) return false;
  return true;
}

/// Stored messages a live entry already prints (its task, its answer).
Set<String> agentExclusions(AgentRunView agent) => {?agent.userMessageId, ?agent.answer?.id};
