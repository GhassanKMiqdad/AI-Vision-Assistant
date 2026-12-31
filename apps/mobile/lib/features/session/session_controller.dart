import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/iris_view.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../settings/settings_controller.dart';

class SessionView {
  const SessionView({
    required this.detail,
    required this.kind,
    this.running,
    this.runError,
    this.pendingQuestion,
    this.askFailure,
    this.focusedAnalysisId,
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

  /// A specific (possibly older) reading opened from an answer's grounding
  /// link; `null` shows the latest reading of [kind].
  final String? focusedAnalysisId;

  Analysis? latest(AnalysisKind k) {
    for (final a in detail.analyses.reversed) {
      if (a.kind == k) return a;
    }
    return null;
  }

  Analysis? get current {
    final f = focusedAnalysisId;
    if (f != null) {
      final a = detail.analysisById(f);
      if (a != null && a.kind == kind) return a;
    }
    return latest(kind);
  }

  /// The focused reading is not the latest of its kind.
  bool get showingOlder {
    final c = current;
    return c != null && latest(kind)?.id != c.id;
  }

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
    String? Function()? focusedAnalysisId,
  }) => SessionView(
    detail: detail ?? this.detail,
    kind: kind ?? this.kind,
    running: running == null ? this.running : running(),
    runError: runError == null ? this.runError : runError(),
    pendingQuestion: pendingQuestion == null ? this.pendingQuestion : pendingQuestion(),
    askFailure: askFailure == null ? this.askFailure : askFailure(),
    focusedAnalysisId: focusedAnalysisId == null ? this.focusedAnalysisId : focusedAnalysisId(),
  );
}

/// One session's detail. The repository it reads is identity-scoped, so a
/// sign-out rebuilds this; a generation token keeps late responses from a
/// previous build out of the new state (R01).
class SessionController extends AsyncNotifier<SessionView> {
  SessionController(this.sessionId);
  final String sessionId;

  int _gen = 0;

  bool _live(int gen) => ref.mounted && gen == _gen && state.hasValue;

  @override
  Future<SessionView> build() async {
    final gen = ++_gen;
    ref.onDispose(() => _gen++);
    final detail = await ref.watch(sessionRepositoryProvider).get(sessionId);
    if (gen != _gen) throw const ApiException(code: ApiErrorCode.cancelled, message: 'superseded');
    final kind = detail.analyses.isEmpty ? AnalysisKind.describe : detail.analyses.last.kind;
    return SessionView(detail: detail, kind: kind);
  }

  SessionView get _view => state.requireValue;

  void select(AnalysisKind kind) {
    if (!state.hasValue) return;
    state = AsyncData(_view.copyWith(kind: kind, runError: () => null, focusedAnalysisId: () => null));
  }

  /// Opens a specific reading (e.g. the one an answer was grounded on).
  void focusAnalysis(String analysisId) {
    if (!state.hasValue) return;
    final a = _view.detail.analysisById(analysisId);
    if (a == null) return;
    state = AsyncData(_view.copyWith(kind: a.kind, focusedAnalysisId: () => a.id, runError: () => null));
  }

  /// Runs an analysis. Processing is synchronous in v1, so the iris analyses
  /// exactly as long as this request is in flight.
  Future<void> run(AnalysisKind kind) async {
    if (!state.hasValue || _view.running != null) return;
    final gen = _gen;
    state = AsyncData(
      _view.copyWith(kind: kind, running: () => kind, runError: () => null, focusedAnalysisId: () => null),
    );
    try {
      final language = ref.read(settingsProvider).language;
      final analysis = await ref.read(sessionRepositoryProvider).analyse(sessionId, kind, language);
      if (!_live(gen)) return;
      final v = _view;
      state = AsyncData(
        v.copyWith(
          detail: v.detail.copyWithDetail(analyses: [...v.detail.analyses, analysis]),
          running: () => null,
        ),
      );
    } on ApiException catch (e) {
      if (!_live(gen)) return;
      state = AsyncData(_view.copyWith(running: () => null, runError: () => e));
    }
  }

  /// Asks a question. [language] is the *answer* language, chosen in the
  /// composer independently of the UI language (defaults to the UI's).
  Future<void> ask(String question, {AvaLanguage? language}) async {
    final q = question.trim();
    if (q.isEmpty || !state.hasValue || _view.pendingQuestion != null) return;
    final gen = _gen;
    state = AsyncData(_view.copyWith(pendingQuestion: () => q, askFailure: () => null));
    try {
      final lang = language ?? ref.read(settingsProvider).language;
      final exchange = await ref.read(sessionRepositoryProvider).ask(sessionId, q, lang);
      if (!_live(gen)) return;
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
      if (!_live(gen)) return;
      state = AsyncData(_view.copyWith(pendingQuestion: () => null, askFailure: () => (q, e)));
    }
  }

  /// Clears a failed question's notice (after it was edited back into the
  /// composer, for example).
  void clearAskFailure() {
    if (!state.hasValue) return;
    state = AsyncData(_view.copyWith(askFailure: () => null));
  }

  Future<void> togglePin() async {
    if (!state.hasValue) return;
    final v = _view;
    final next = !v.detail.pinned;
    state = AsyncData(v.copyWith(detail: v.detail.copyWithDetail(pinned: next)));
    final gen = _gen;
    try {
      await ref.read(sessionRepositoryProvider).setPinned(sessionId, next);
    } on ApiException {
      if (!_live(gen)) return;
      state = AsyncData(_view.copyWith(detail: _view.detail.copyWithDetail(pinned: !next)));
      rethrow;
    }
  }

  Future<void> rename(String title) async {
    final t = title.trim();
    if (!state.hasValue || t.isEmpty || t == _view.detail.title) return;
    final gen = _gen;
    final summary = await ref.read(sessionRepositoryProvider).rename(sessionId, t);
    if (!_live(gen)) return;
    state = AsyncData(_view.copyWith(detail: _view.detail.copyWithDetail(title: summary.title)));
  }

  Future<void> delete() => ref.read(sessionRepositoryProvider).delete(sessionId);

  /// Re-reads the session without a loading flash (agent tools may have added
  /// analyses, tags or a new title). Failures keep the current view.
  Future<void> reload() async {
    final gen = _gen;
    try {
      final repo = ref.read(sessionRepositoryProvider);
      final detail = await repo.get(sessionId);
      if (!_live(gen)) return;
      final before = _view.detail;
      state = AsyncData(_view.copyWith(detail: detail));
      if (before.title != detail.title || before.pinned != detail.pinned || before.tags.join() != detail.tags.join()) {
        // An agent tool renamed or retagged it: keep lists in step.
        repo.changes.emit(SessionUpdated(detail.toSummary()));
      }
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

/// Small list thumbnail (`variant=thumb`); the stage keeps the preview.
final sessionThumbProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, id) {
  return ref.watch(sessionRepositoryProvider).thumb(id);
});

/// One document page (v1.2 pages endpoint), preview or thumb.
typedef PageImageKey = ({String sessionId, int page, ImageVariant variant});

final pageImageProvider = FutureProvider.autoDispose.family<Uint8List, PageImageKey>((ref, k) {
  return ref.watch(sessionRepositoryProvider).page(k.sessionId, k.page, variant: k.variant);
});
