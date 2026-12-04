import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/iris_view.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../settings/settings_controller.dart';

class SessionView {
  const SessionView({
    required this.detail,
    required this.kind,
    this.running,
    this.runError,
    this.pendingQuestion,
    this.askFailure,
  });

  final SessionDetail detail;

  /// The reading currently shown on the plate.
  final AnalysisKind kind;

  /// The analysis request actually in flight (drives the analysing iris).
  final AnalysisKind? running;

  /// Transport-level failure of the last run (the API never stored a result).
  final ApiException? runError;

  /// A question whose request is in flight.
  final String? pendingQuestion;

  /// A question whose request failed before the API could store it.
  final (String, ApiException)? askFailure;

  Analysis? latest(AnalysisKind k) {
    for (final a in detail.analyses.reversed) {
      if (a.kind == k) return a;
    }
    return null;
  }

  Analysis? get current => latest(kind);

  /// 1-based sequence of [current] among all analyses of this plate.
  int get currentSequence {
    final c = current;
    if (c == null) return detail.analyses.length + 1;
    return detail.analyses.indexOf(c) + 1;
  }

  bool get busy => running != null || pendingQuestion != null;

  IrisState get iris {
    if (busy) return IrisState.analysing;
    if (runError != null && running == null) return IrisState.error;
    final c = current;
    if (c == null) return IrisState.armed;
    return c.isFailed ? IrisState.error : IrisState.resolved;
  }

  SessionView copyWith({
    SessionDetail? detail,
    AnalysisKind? kind,
    AnalysisKind? Function()? running,
    ApiException? Function()? runError,
    String? Function()? pendingQuestion,
    (String, ApiException)? Function()? askFailure,
  }) => SessionView(
    detail: detail ?? this.detail,
    kind: kind ?? this.kind,
    running: running == null ? this.running : running(),
    runError: runError == null ? this.runError : runError(),
    pendingQuestion: pendingQuestion == null ? this.pendingQuestion : pendingQuestion(),
    askFailure: askFailure == null ? this.askFailure : askFailure(),
  );
}

class SessionController extends AsyncNotifier<SessionView> {
  SessionController(this.sessionId);
  final String sessionId;

  @override
  Future<SessionView> build() async {
    final detail = await ref.watch(sessionRepositoryProvider).get(sessionId);
    final kind = detail.analyses.isEmpty ? AnalysisKind.describe : detail.analyses.last.kind;
    return SessionView(detail: detail, kind: kind);
  }

  SessionView get _view => state.requireValue;

  void select(AnalysisKind kind) {
    if (!state.hasValue) return;
    state = AsyncData(_view.copyWith(kind: kind, runError: () => null));
  }

  /// Runs an analysis. Processing is synchronous in v1, so the iris analyses
  /// exactly as long as this request is in flight.
  Future<void> run(AnalysisKind kind) async {
    if (!state.hasValue || _view.running != null) return;
    state = AsyncData(_view.copyWith(kind: kind, running: () => kind, runError: () => null));
    try {
      final language = ref.read(settingsProvider).language;
      final analysis = await ref.read(sessionRepositoryProvider).analyse(sessionId, kind, language);
      if (!ref.mounted) return;
      final v = _view;
      state = AsyncData(
        v.copyWith(
          detail: v.detail.copyWithDetail(analyses: [...v.detail.analyses, analysis]),
          running: () => null,
        ),
      );
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(_view.copyWith(running: () => null, runError: () => e));
    }
  }

  Future<void> ask(String question) async {
    final q = question.trim();
    if (q.isEmpty || !state.hasValue || _view.pendingQuestion != null) return;
    state = AsyncData(_view.copyWith(pendingQuestion: () => q, askFailure: () => null));
    try {
      final language = ref.read(settingsProvider).language;
      final exchange = await ref.read(sessionRepositoryProvider).ask(sessionId, q, language);
      if (!ref.mounted) return;
      final v = _view;
      state = AsyncData(
        v.copyWith(
          detail: v.detail.copyWithDetail(
            messages: [...v.detail.messages, exchange.userMessage, exchange.assistantMessage],
          ),
          pendingQuestion: () => null,
        ),
      );
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(_view.copyWith(pendingQuestion: () => null, askFailure: () => (q, e)));
    }
  }

  Future<void> togglePin() async {
    if (!state.hasValue) return;
    final v = _view;
    final next = !v.detail.pinned;
    state = AsyncData(v.copyWith(detail: v.detail.copyWithDetail(pinned: next)));
    try {
      await ref.read(sessionRepositoryProvider).setPinned(sessionId, next);
    } on ApiException {
      if (!ref.mounted) return;
      state = AsyncData(_view.copyWith(detail: _view.detail.copyWithDetail(pinned: !next)));
      rethrow;
    }
  }

  Future<void> delete() => ref.read(sessionRepositoryProvider).delete(sessionId);

  /// Re-reads the session without a loading flash (agent tools may have added
  /// analyses, tags or a new title). Failures keep the current view.
  Future<void> reload() async {
    try {
      final detail = await ref.read(sessionRepositoryProvider).get(sessionId);
      if (!ref.mounted || !state.hasValue) return;
      state = AsyncData(_view.copyWith(detail: detail));
    } on ApiException {
      // The stale view is still truthful about what it shows.
    }
  }
}

final sessionControllerProvider = AsyncNotifierProvider.autoDispose.family<SessionController, SessionView, String>(
  SessionController.new,
);

final sessionImageProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, id) {
  return ref.watch(sessionRepositoryProvider).image(id);
});

/// Small archive thumbnail (`variant=thumb`); the stage keeps the preview.
final sessionThumbProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, id) {
  return ref.watch(sessionRepositoryProvider).thumb(id);
});
