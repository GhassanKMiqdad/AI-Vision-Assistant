import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/ava_typography.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/viewfinder.dart';
import '../../data/providers.dart';
import 'image_source.dart';
import 'workspace_controller.dart';

/// Home. A concise heading, then the three ways in (Take a photo · Choose
/// image · Document) *before* anything else, so the primary action is on
/// screen without scrolling on small phones. The stage below frames what is
/// being looked at; the iris there is the capture target and the state
/// indicator.
class WorkspaceScreen extends ConsumerWidget {
  const WorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final state = ref.watch(workspaceControllerProvider);
    final ctrl = ref.read(workspaceControllerProvider.notifier);
    final caps = ref.watch(capabilitiesProvider);
    final limits = ref.watch(uploadLimitsProvider);

    ref.listen(workspaceControllerProvider, (prev, next) {
      final session = next.session;
      if (next.phase == WorkspacePhase.done && prev?.phase != WorkspacePhase.done && session != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!context.mounted) return;
          await context.push(Routes.session(session.id, fresh: true));
          ctrl.reset();
        });
      }
    });

    final types = limits.acceptedMimeTypes.map(mimeToken).join(' · ');
    final busy = state.busy;

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s2),
          child: BrandMark(state: state.iris),
        ),
      ),
      banner: caps.when(
        data: (c) => CapabilityBanner(capabilities: c, offline: c == null),
        loading: () => null,
        error: (_, _) => const CapabilityBanner(capabilities: null, offline: true),
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final gutter = c.maxWidth >= AvaBreakpoint.medium ? AvaLayout.gutterMedium : AvaLayout.gutterCompact;
          return SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(gutter, AvaSpace.s5, gutter, AvaSpace.s6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AvaLayout.readingMax),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(l.workspaceTitle, style: ava.text.displayM.copyWith(fontSize: ava.text.displayM.fontSize! * 0.9)),
                    ),
                    const SizedBox(height: AvaSpace.s2),
                    Text(l.workspaceLede, style: ava.text.body.copyWith(color: p.textSecondary)),
                    const SizedBox(height: AvaSpace.s5),
                    AvaButton(
                      key: const ValueKey('action-capture'),
                      label: l.actionCapture,
                      glyph: AvaGlyphKind.camera,
                      semanticHint: l.actionCaptureHint,
                      large: true,
                      expand: true,
                      busy: state.phase == WorkspacePhase.picking && state.lastSource == CaptureSource.camera,
                      onPressed: busy ? null : () => ctrl.capture(CaptureSource.camera),
                    ),
                    const SizedBox(height: AvaSpace.s3),
                    _SecondaryActions(
                      onLibrary: busy ? null : () => ctrl.capture(CaptureSource.library),
                      onDocument: busy ? null : () => ctrl.capture(CaptureSource.document),
                    ),
                    if (state.phase == WorkspacePhase.failed && state.failure != null) ...[
                      const SizedBox(height: AvaSpace.s4),
                      _Failure(state: state),
                    ],
                    const SizedBox(height: AvaSpace.s5),
                    _Stage(state: state),
                    const SizedBox(height: AvaSpace.s4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.only(top: 2, end: AvaSpace.s2),
                          child: AvaGlyph(AvaGlyphKind.info, size: 18, color: p.textSecondary),
                        ),
                        Expanded(
                          child: Text(
                            l.acceptedLine(ltr(types), formatBytes(limits.maxUploadBytes)),
                            key: const ValueKey('accepted-line'),
                            style: ava.text.small,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SecondaryActions extends StatelessWidget {
  const _SecondaryActions({required this.onLibrary, required this.onDocument});
  final VoidCallback? onLibrary;
  final VoidCallback? onDocument;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final library = AvaButton.secondary(
      key: const ValueKey('action-library'),
      label: l.actionLibrary,
      glyph: AvaGlyphKind.library,
      expand: true,
      onPressed: onLibrary,
    );
    final document = AvaButton.secondary(
      key: const ValueKey('action-document'),
      label: l.actionDocument,
      glyph: AvaGlyphKind.document,
      semanticHint: l.actionDocumentHint,
      expand: true,
      onPressed: onDocument,
    );
    // Side by side when they fit; stacked under large text.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [library, const SizedBox(height: AvaSpace.s3), document],
      );
    }
    return Row(
      children: [
        Expanded(child: library),
        const SizedBox(width: AvaSpace.s3),
        Expanded(child: document),
      ],
    );
  }
}

class _Failure extends ConsumerWidget {
  const _Failure({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ctrl = ref.read(workspaceControllerProvider.notifier);
    final f = state.failure!;
    return StateNotice(
      key: const ValueKey('upload-failure'),
      kind: NoticeKind.error,
      compact: true,
      title: l.uploadFailedTitle,
      body: _failureText(context, ref, f),
      secondary: switch (f) {
        UploadFailed(:final error) when error.requestId != null => l.requestId(error.requestId!),
        _ => null,
      },
      actionLabel: l.tryAgain,
      onAction: ctrl.retry,
      secondaryActionLabel: l.dismiss,
      onSecondaryAction: ctrl.reset,
    );
  }

  String _failureText(BuildContext context, WidgetRef ref, WorkspaceFailure f) {
    final l = context.l10n;
    final limits = ref.read(uploadLimitsProvider);
    return switch (f) {
      RejectedLocally(reason: UploadRejection.tooLarge) => l.errFileTooLarge(formatBytes(limits.maxUploadBytes)),
      RejectedLocally(reason: UploadRejection.unsupportedType) => l.errUnsupportedType(
        limits.acceptedMimeTypes.map(mimeToken).join(', '),
      ),
      RejectedLocally(reason: UploadRejection.empty) => l.errInvalidImage,
      UploadFailed(:final error) => describeApiError(
        l,
        error,
        origin: ref.read(appConfigProvider).apiOrigin,
        limits: limits,
      ),
      PickerFailed(:final permission, :final source) =>
        !permission
            ? l.cameraUnavailable
            : (source == CaptureSource.camera ? l.permissionCameraGuide : l.permissionLibraryGuide),
    };
  }
}

/// The framed stage: the iris when empty (tap to capture), the picked image
/// with a compact iris and honest byte progress while uploading.
class _Stage extends ConsumerWidget {
  const _Stage({required this.state});
  final WorkspaceState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final ctrl = ref.read(workspaceControllerProvider.notifier);
    final picked = state.picked;
    final uploading = state.phase == WorkspacePhase.uploading;

    final meta = MetaStrip(
      items: [
        if (picked == null) ava.text.microCase(l.stageEmpty) else ava.text.microCase(state.iris.status(l)),
        if (picked != null && picked.isPdf) picked.name,
        if (picked != null) formatBytes(picked.size),
        if (picked?.mimeType != null) mimeToken(picked!.mimeType!),
      ],
      trailing: 'f/${(1 / math.max(0.06, state.iris.aperture) * 2.8).toStringAsFixed(1)}',
    );

    Widget content;
    if (picked != null && picked.mimeType?.startsWith('image/') == true) {
      final image = Image.memory(picked.bytes, fit: BoxFit.contain, gaplessPlayback: true);
      final session = state.session;
      content = Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            image: true,
            label: l.selectedFile,
            child: session == null ? image : Hero(tag: 'plate-image-${session.id}', child: image),
          ),
          if (uploading)
            PositionedDirectional(
              top: AvaSpace.s2,
              end: AvaSpace.s2,
              child: IrisView(state: state.iris, size: 44, showStatus: context.reduceMotion),
            ),
        ],
      );
    } else if (picked != null) {
      // A document: no local preview is rendered; say what it is.
      content = Center(
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IrisView(
              key: const ValueKey('workspace-iris'),
              state: state.iris,
              size: 56,
              showStatus: context.reduceMotion,
            ),
            const SizedBox(height: AvaSpace.s3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AvaGlyph(AvaGlyphKind.document, color: p.textSecondary),
                const SizedBox(width: AvaSpace.s2),
                Flexible(
                  child: Text(
                    picked.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: dataDirection(picked.name),
                    style: ava.text.body,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } else {
      content = Center(
        child: LayoutBuilder(
          builder: (context, c) {
            // With reduced motion the state is also written under the iris:
            // leave room for that line at the reader's text size.
            final micro = ava.text.micro;
            final status = context.reduceMotion
                ? AvaSpace.s3 + MediaQuery.textScalerOf(context).scale(micro.fontSize!) * (micro.height ?? 1.4) + 2
                : 0.0;
            final size = math.max(40.0, math.min(148.0, math.min(c.maxWidth, c.maxHeight - status) * 0.86));
            return IrisView(
              key: const ValueKey('workspace-iris'),
              state: state.iris,
              size: size,
              showStatus: context.reduceMotion,
              semanticHint: l.actionCaptureHint,
              onTap: state.busy ? null : () => ctrl.capture(CaptureSource.camera),
              onPressChanged: ctrl.arm,
            );
          },
        ),
      );
    }

    final contentHeight = picked == null ? 120.0 : 164.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AvaRadius.panel),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AvaRadius.panel),
          border: Border.all(color: p.hairline),
        ),
        child: StageSurface(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(AvaSpace.s2),
            child: Viewfinder(
              active: picked != null,
              inset: AvaSpace.s4,
              bracket: 14,
              child: Column(
                children: [
                  meta,
                  const SizedBox(height: AvaSpace.s2),
                  if (picked != null && picked.isPdf)
                    // Text, not a picture: grows with the reader's text size.
                    ConstrainedBox(constraints: BoxConstraints(minHeight: contentHeight), child: content)
                  else
                    SizedBox(height: contentHeight, child: content),
                  const SizedBox(height: AvaSpace.s2),
                  if (uploading)
                    _UploadProgress(state: state, onCancel: ctrl.cancelUpload)
                  else
                    ExcludeSemantics(
                      child: Text(
                        picked == null ? l.stageHint : '',
                        textAlign: TextAlign.center,
                        style: ava.text.small.copyWith(color: p.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Honest progress: driven by real bytes sent (dio `onSendProgress`). Before
/// the first byte count arrives it says "Starting upload…" and shows no
/// percentage.
class _UploadProgress extends StatelessWidget {
  const _UploadProgress({required this.state, required this.onCancel});
  final WorkspaceState state;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final progress = state.progress;
    final label = progress == null ? l.uploadPreparing : l.uploadingProgress((progress * 100).round());
    final bytes = (state.sent != null && state.total != null)
        ? l.uploadSent(formatBytes(state.sent!), formatBytes(state.total!))
        : null;
    return Column(
      key: const ValueKey('upload-progress'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: [label, ?bytes].join(', '),
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: ava.text.label.weight(600).copyWith(color: p.textPrimary)),
                      if (bytes != null) Text(bytes, style: ava.text.data.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ),
              ),
            ),
            AvaButton.secondary(key: const ValueKey('upload-cancel'), label: l.cancel, onPressed: onCancel),
          ],
        ),
        const SizedBox(height: AvaSpace.s2),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Container(height: 4, color: p.hairline),
                  AnimatedContainer(
                    duration: context.motion(AvaDurations.quick),
                    height: 4,
                    width: c.maxWidth * (progress ?? 0),
                    color: p.lumen,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
