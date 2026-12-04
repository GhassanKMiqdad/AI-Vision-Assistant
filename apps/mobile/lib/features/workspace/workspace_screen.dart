import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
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

/// The light table. One hero moment: the iris on the empty stage, which is
/// also the capture target.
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

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s2),
          child: BrandMark(state: state.iris),
        ),
        actions: [
          GlyphButton(glyph: AvaGlyphKind.archive, label: l.navArchive, onPressed: () => context.push(Routes.history)),
          GlyphButton(
            glyph: AvaGlyphKind.settings,
            label: l.navSettings,
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      banner: caps.when(
        data: (c) => CapabilityBanner(capabilities: c, offline: c == null),
        loading: () => null,
        error: (_, _) => const CapabilityBanner(capabilities: null, offline: true),
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final stageH = math.max(280.0, math.min(c.maxHeight * 0.56, c.maxWidth * 1.05));
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: stageH,
                  child: _Stage(state: state, limits: types),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s5, AvaSpace.s5, AvaSpace.s7),
                sliver: SliverList.list(
                  children: [
                    if (state.phase == WorkspacePhase.failed && state.failure != null) ...[
                      StateNotice(
                        kind: NoticeKind.error,
                        compact: true,
                        title: l.uploadFailedTitle,
                        body: _failureText(context, ref, state.failure!),
                        secondary: switch (state.failure) {
                          UploadFailed(:final error) when error.requestId != null => l.requestId(error.requestId!),
                          _ => null,
                        },
                        actionLabel: l.tryAgain,
                        onAction: ctrl.retry,
                      ),
                      const SizedBox(height: AvaSpace.s2),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AvaButton.quiet(label: l.dismiss, onPressed: ctrl.reset),
                      ),
                      const SizedBox(height: AvaSpace.s5),
                    ],
                    Semantics(
                      header: true,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${l.taglineSee} '),
                            TextSpan(
                              text: '${l.taglineUnderstand} ',
                              style: TextStyle(color: p.textSecondary),
                            ),
                            TextSpan(
                              text: l.taglineExplore,
                              style: TextStyle(color: p.textTertiary),
                            ),
                          ],
                        ),
                        style: ava.text.displayM,
                      ),
                    ),
                    const SizedBox(height: AvaSpace.s3),
                    Text(l.workspaceLede, style: ava.text.body.copyWith(color: p.textSecondary)),
                    const SizedBox(height: AvaSpace.s5),
                    Wrap(
                      spacing: AvaSpace.s5,
                      runSpacing: AvaSpace.s3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AvaButton(
                          label: l.actionCapture,
                          glyph: AvaGlyphKind.camera,
                          semanticHint: l.actionCaptureHint,
                          busy: state.phase == WorkspacePhase.uploading,
                          onPressed: state.busy ? null : () => ctrl.capture(CaptureSource.camera),
                        ),
                        AvaButton.quiet(
                          label: l.actionLibrary,
                          glyph: AvaGlyphKind.library,
                          onPressed: state.busy ? null : () => ctrl.capture(CaptureSource.library),
                        ),
                        AvaButton.quiet(
                          key: const ValueKey('action-document'),
                          label: l.actionDocument,
                          glyph: AvaGlyphKind.document,
                          semanticHint: l.actionDocumentHint,
                          onPressed: state.busy ? null : () => ctrl.capture(CaptureSource.document),
                        ),
                      ],
                    ),
                    const SizedBox(height: AvaSpace.s5),
                    const HairlineDivider(),
                    const SizedBox(height: AvaSpace.s3),
                    MetaStrip(items: [l.acceptedLine(ltr(types), formatBytes(limits.maxUploadBytes))]),
                  ],
                ),
              ),
            ],
          );
        },
      ),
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
      PickerFailed(:final permission) => permission ? l.permissionDenied : l.cameraUnavailable,
    };
  }
}

class _Stage extends ConsumerWidget {
  const _Stage({required this.state, required this.limits});
  final WorkspaceState state;
  final String limits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final ctrl = ref.read(workspaceControllerProvider.notifier);
    final picked = state.picked;
    final session = state.session;

    final top = MetaStrip(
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
      content = Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            image: true,
            label: l.irisIngest,
            child: session == null ? image : Hero(tag: 'plate-image-${session.id}', child: image),
          ),
          if (state.phase == WorkspacePhase.uploading)
            Center(
              child: IrisView(state: state.iris, size: 88, showStatus: context.reduceMotion),
            ),
        ],
      );
    } else {
      content = Center(
        child: LayoutBuilder(
          builder: (context, c) {
            final size = math.min(220.0, math.min(c.maxWidth, c.maxHeight) * 0.78);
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

    return StageSurface(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AvaSpace.s3),
        child: Viewfinder(
          active: picked != null,
          inset: AvaSpace.s5,
          child: Column(
            children: [
              top,
              const SizedBox(height: AvaSpace.s3),
              Expanded(child: content),
              const SizedBox(height: AvaSpace.s3),
              if (state.phase == WorkspacePhase.uploading)
                _ProgressRule(
                  progress: state.progress ?? 0,
                  label: l.uploadingProgress(((state.progress ?? 0) * 100).round()),
                )
              else
                ExcludeSemantics(
                  child: Text(
                    ava.text.microCase(picked == null ? l.stageHint : ''),
                    style: ava.text.micro.copyWith(color: p.textTertiary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Honest progress: a Lumen rule driven by real bytes sent.
class _ProgressRule extends StatelessWidget {
  const _ProgressRule({required this.progress, required this.label});
  final double progress;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: ava.text.data.copyWith(color: p.lumen)),
            const SizedBox(height: AvaSpace.s2),
            LayoutBuilder(
              builder: (context, c) {
                return Stack(
                  children: [
                    Container(height: 1, color: p.hairline),
                    AnimatedContainer(
                      duration: context.motion(AvaDurations.quick),
                      height: 2,
                      width: c.maxWidth * progress.clamp(0, 1),
                      color: p.lumen,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
