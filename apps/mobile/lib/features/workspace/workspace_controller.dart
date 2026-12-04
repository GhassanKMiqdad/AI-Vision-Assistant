import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/iris_view.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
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
  const PickerFailed({required this.permission});
  final bool permission;
}

class WorkspaceState {
  const WorkspaceState({
    this.phase = WorkspacePhase.idle,
    this.picked,
    this.progress,
    this.failure,
    this.session,
    this.lastSource,
  });

  final WorkspacePhase phase;
  final PickedImage? picked;

  /// Upload progress 0..1, from real byte counts; `null` when unknown.
  final double? progress;
  final WorkspaceFailure? failure;
  final SessionDetail? session;
  final CaptureSource? lastSource;

  IrisState get iris => switch (phase) {
    WorkspacePhase.idle => IrisState.idle,
    WorkspacePhase.armed || WorkspacePhase.picking => IrisState.armed,
    WorkspacePhase.uploading => IrisState.ingest,
    WorkspacePhase.failed => IrisState.error,
    WorkspacePhase.done => IrisState.resolved,
  };

  bool get busy => phase == WorkspacePhase.picking || phase == WorkspacePhase.uploading;
}

class WorkspaceController extends Notifier<WorkspaceState> {
  @override
  WorkspaceState build() => const WorkspaceState();

  void arm(bool armed) {
    if (state.busy || state.phase == WorkspacePhase.failed) return;
    state = WorkspaceState(phase: armed ? WorkspacePhase.armed : WorkspacePhase.idle);
  }

  void reset() => state = const WorkspaceState();

  Future<void> capture(CaptureSource source) async {
    if (state.busy) return;
    state = WorkspaceState(phase: WorkspacePhase.picking, lastSource: source);
    PickedImage? picked;
    try {
      picked = await ref.read(imageSourceProvider).pick(source, maxBytes: ref.read(uploadLimitsProvider).maxUploadBytes);
    } on PlatformException catch (e) {
      final permission = e.code.contains('denied') || e.code.contains('access');
      state = WorkspaceState(
        phase: WorkspacePhase.failed,
        failure: PickerFailed(permission: permission),
        lastSource: source,
      );
      return;
    }
    if (picked == null) {
      state = const WorkspaceState();
      return;
    }
    await upload(picked, source: source);
  }

  Future<void> upload(PickedImage picked, {CaptureSource? source}) async {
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
    state = WorkspaceState(phase: WorkspacePhase.uploading, picked: picked, progress: 0, lastSource: source);
    try {
      final session = await ref
          .read(sessionRepositoryProvider)
          .create(
            bytes: picked.bytes,
            filename: picked.name,
            mimeType: picked.mimeType!,
            language: ref.read(settingsProvider).language,
            onProgress: (sent, total) {
              if (total > 0 && state.phase == WorkspacePhase.uploading) {
                state = WorkspaceState(
                  phase: WorkspacePhase.uploading,
                  picked: picked,
                  progress: sent / total,
                  lastSource: source,
                );
              }
            },
          );
      state = WorkspaceState(phase: WorkspacePhase.done, picked: picked, session: session, lastSource: source);
    } on ApiException catch (e) {
      state = WorkspaceState(
        phase: WorkspacePhase.failed,
        picked: picked,
        failure: UploadFailed(e),
        lastSource: source,
      );
    }
  }

  /// Retries the last upload, or re-opens the last source if nothing was
  /// picked.
  Future<void> retry() async {
    final picked = state.picked;
    final failure = state.failure;
    if (picked != null && failure is UploadFailed) return upload(picked, source: state.lastSource);
    return capture(state.lastSource ?? CaptureSource.library);
  }
}

final workspaceControllerProvider = NotifierProvider<WorkspaceController, WorkspaceState>(WorkspaceController.new);
