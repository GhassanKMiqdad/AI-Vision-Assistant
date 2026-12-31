import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/iris_view.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart' show currentIdentityProvider;
import '../settings/settings_controller.dart';
import 'image_source.dart';

enum WorkspacePhase { idle, armed, picking, uploading, failed, done }

sealed class WorkspaceFailure {
  const WorkspaceFailure();
}

class RejectedLocally extends WorkspaceFailure {
  const RejectedLocally(this.reason);
  final UploadRejection reason;
}

class UploadFailed extends WorkspaceFailure {
  const UploadFailed(this.error);
  final ApiException error;
}

class PickerFailed extends WorkspaceFailure {
  const PickerFailed({required this.permission, this.source});
  final bool permission;
  final CaptureSource? source;
}

class WorkspaceState {
  const WorkspaceState({
    this.phase = WorkspacePhase.idle,
    this.picked,
    this.sent,
    this.total,
    this.failure,
    this.session,
    this.lastSource,
  });

  final WorkspacePhase phase;
  final PickedImage? picked;

  /// Real bytes sent / total from dio's `onSendProgress`; `null` until the
  /// first progress event (no invented percentages).
  final int? sent;
  final int? total;
  final WorkspaceFailure? failure;
  final SessionDetail? session;
  final CaptureSource? lastSource;

  /// Upload progress 0..1 from real byte counts; `null` when unknown.
  double? get progress => (sent == null || total == null || total == 0) ? null : (sent! / total!).clamp(0.0, 1.0);

  IrisState get iris => switch (phase) {
    WorkspacePhase.idle => IrisState.idle,
    WorkspacePhase.armed || WorkspacePhase.picking => IrisState.armed,
    WorkspacePhase.uploading => IrisState.ingest,
    WorkspacePhase.failed => IrisState.error,
    WorkspacePhase.done => IrisState.resolved,
  };

  bool get busy => phase == WorkspacePhase.picking || phase == WorkspacePhase.uploading;

  /// Retry re-sends [picked] (only after a transport/server failure).
  bool get canRetryUpload => picked != null && failure is UploadFailed;
}

/// The upload draft. Scoped to the signed-in identity (R01): when the account
/// changes or signs out, [build] runs again, the draft (picked bytes, retry
/// target, session) is dropped, any upload in flight is cancelled, and late
/// responses from it are ignored (generation token).
class WorkspaceController extends Notifier<WorkspaceState> {
  int _generation = 0;
  CancelToken? _upload;

  @override
  WorkspaceState build() {
    ref.watch(currentIdentityProvider);
    _generation++;
    ref.onDispose(() {
      // Any request started before this point is now stale.
      _generation++;
      _upload?.cancel('identity changed');
      _upload = null;
    });
    return const WorkspaceState();
  }

  bool _current(int gen) => gen == _generation;

  void arm(bool armed) {
    if (state.busy || state.phase == WorkspacePhase.failed) return;
    state = WorkspaceState(phase: armed ? WorkspacePhase.armed : WorkspacePhase.idle);
  }

  void reset() {
    _generation++;
    _upload?.cancel('reset');
    _upload = null;
    state = const WorkspaceState();
  }

  /// Cancels the upload in flight (the user pressed Cancel).
  void cancelUpload() {
    if (state.phase != WorkspacePhase.uploading) return;
    reset();
  }

  Future<void> capture(CaptureSource source) async {
    if (state.busy) return;
    final gen = ++_generation;
    state = WorkspaceState(phase: WorkspacePhase.picking, lastSource: source);
    PickedImage? picked;
    try {
      picked = await ref.read(imageSourceProvider).pick(source, maxBytes: ref.read(uploadLimitsProvider).maxUploadBytes);
    } on PlatformException catch (e) {
      if (!_current(gen)) return;
      final permission = e.code.contains('denied') || e.code.contains('access');
      state = WorkspaceState(
        phase: WorkspacePhase.failed,
        failure: PickerFailed(permission: permission, source: source),
        lastSource: source,
      );
      return;
    }
    if (!_current(gen)) return;
    if (picked == null) {
      state = const WorkspaceState();
      return;
    }
    await upload(picked, source: source);
  }

  Future<void> upload(PickedImage picked, {CaptureSource? source}) async {
    final gen = ++_generation;
    final limits = ref.read(uploadLimitsProvider);
    final rejection = validateUpload(picked, limits);
    if (rejection != null) {
      state = WorkspaceState(
        phase: WorkspacePhase.failed,
        picked: picked,
        failure: RejectedLocally(rejection),
        lastSource: source,
      );
      return;
    }
    _upload?.cancel('superseded');
    final cancel = _upload = CancelToken();
    final repo = ref.read(sessionRepositoryProvider);
    state = WorkspaceState(phase: WorkspacePhase.uploading, picked: picked, lastSource: source);
    try {
      final session = await repo.create(
        bytes: picked.bytes,
        filename: picked.name,
        mimeType: picked.mimeType!,
        language: ref.read(settingsProvider).language,
        cancelToken: cancel,
        onProgress: (sent, total) {
          if (!_current(gen) || state.phase != WorkspacePhase.uploading) return;
          state = WorkspaceState(
            phase: WorkspacePhase.uploading,
            picked: picked,
            sent: sent,
            total: total > 0 ? total : null,
            lastSource: source,
          );
        },
      );
      if (!_current(gen)) return;
      state = WorkspaceState(phase: WorkspacePhase.done, picked: picked, session: session, lastSource: source);
    } on ApiException catch (e) {
      if (!_current(gen) || e.code == ApiErrorCode.cancelled) return;
      state = WorkspaceState(
        phase: WorkspacePhase.failed,
        picked: picked,
        failure: UploadFailed(e),
        lastSource: source,
      );
    } finally {
      if (identical(_upload, cancel)) _upload = null;
    }
  }

  /// Retries the last upload, or re-opens the last source if nothing was
  /// picked.
  Future<void> retry() async {
    final picked = state.picked;
    if (picked != null && state.canRetryUpload) return upload(picked, source: state.lastSource);
    return capture(state.lastSource ?? CaptureSource.library);
  }
}

final workspaceControllerProvider = NotifierProvider<WorkspaceController, WorkspaceState>(WorkspaceController.new);
