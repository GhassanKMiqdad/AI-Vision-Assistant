import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';
import 'iris_view.dart';
import 'primitives.dart';

enum NoticeKind { empty, loading, error }

/// Empty / loading / error states. No skeleton shimmer pretending data
/// exists: a small iris in the matching state, a serif line and plain text.
class StateNotice extends StatelessWidget {
  const StateNotice({
    super.key,
    required this.kind,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.secondary,
    this.compact = false,
  });

  final NoticeKind kind;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final iris = switch (kind) {
      NoticeKind.empty => IrisState.idle,
      NoticeKind.loading => IrisState.analysing,
      NoticeKind.error => IrisState.error,
    };
    return Semantics(
      container: true,
      liveRegion: kind != NoticeKind.empty,
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: kind == NoticeKind.error ? p.danger : p.hairline,
              width: kind == NoticeKind.error ? 2 : 1,
            ),
          ),
        ),
        padding: const EdgeInsetsDirectional.only(start: AvaSpace.s4, top: AvaSpace.s2, bottom: AvaSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            IrisView(state: iris, size: compact ? 28 : 40),
            const SizedBox(height: AvaSpace.s3),
            Text(title, style: compact ? ava.text.title : ava.text.displayM),
            if (body != null) ...[
              const SizedBox(height: AvaSpace.s2),
              Text(body!, style: ava.text.body.copyWith(color: p.textSecondary)),
            ],
            if (secondary != null) ...[
              const SizedBox(height: AvaSpace.s2),
              Text(secondary!, style: ava.text.data.copyWith(color: p.textTertiary)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AvaSpace.s4),
              AvaButton(
                label: actionLabel!,
                onPressed: onAction,
                tone: kind == NoticeKind.error ? AvaButtonTone.quiet : AvaButtonTone.primary,
                glyph: null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown whenever vision is not `live`: the honesty contract made visible.
class CapabilityBanner extends StatelessWidget {
  const CapabilityBanner({super.key, required this.capabilities, this.offline = false});

  final Capabilities? capabilities;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final vision = capabilities?.vision;

    final (String, String)? copy = offline
        ? (l.statusError, l.capOffline)
        : switch (vision?.mode) {
            ProviderMode.basic => (l.capBasicTitle, l.capBasicBody),
            ProviderMode.demo => (l.capDemoTitle, l.capDemoBody),
            ProviderMode.unavailable => (l.capUnavailableTitle, l.capUnavailableBody),
            _ => null,
          };
    if (copy == null) return const SizedBox.shrink();
    final note = offline ? null : vision?.note;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(bottom: BorderSide(color: p.hairline)),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s3, AvaSpace.s4, AvaSpace.s3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 3),
              child: Container(width: 8, height: 8, color: p.warning),
            ),
            const SizedBox(width: AvaSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ava.text.microCase(copy.$1), style: ava.text.micro.copyWith(color: p.warning)),
                  const SizedBox(height: AvaSpace.s1),
                  Text(copy.$2, style: ava.text.small.copyWith(color: p.textPrimary)),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: AvaSpace.s1),
                    Text(note, style: ava.text.data.copyWith(color: p.textTertiary)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// BASIC / DEMO stamp. Part of the design, not a footnote: a framed mono
/// stamp, set very slightly off-axis like an ink stamp.
class ProvenanceStamp extends StatelessWidget {
  const ProvenanceStamp({super.key, required this.mode, this.tilt = true});

  final ProviderMode mode;
  final bool tilt;

  @override
  Widget build(BuildContext context) {
    if (!mode.needsStamp) return const SizedBox.shrink();
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final color = ava.palette.iris;
    final word = mode == ProviderMode.demo ? l.stampDemo : l.stampBasic;
    final stamp = Container(
      key: ValueKey('stamp-${mode.wire}'),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.25),
        borderRadius: BorderRadius.circular(AvaRadius.instrument),
      ),
      child: Text(
        ava.text.microCase(word),
        style: (ava.text.isArabic ? ava.text.micro : ava.text.data.copyWith(letterSpacing: 1.4, fontSize: 11)).copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return Semantics(
      label: l.stampSemantics(word),
      child: ExcludeSemantics(child: tilt ? Transform.rotate(angle: -0.028, child: stamp) : stamp),
    );
  }
}

/// `MODEL · MODE · 1.4 s` in mono, with the stamp when not live.
class ProvenanceLine extends StatelessWidget {
  const ProvenanceLine({super.key, required this.provider, this.duration, this.at});

  final ProviderRef provider;
  final Duration? duration;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final mode = switch (provider.mode) {
      ProviderMode.live => l.modeLive,
      ProviderMode.basic => l.modeBasic,
      ProviderMode.demo => l.modeDemo,
      ProviderMode.unavailable => l.capUnavailableTitle,
    };
    final model = provider.model ?? provider.provider;
    // In basic/demo mode there is no model; don't print "BASIC · BASIC".
    final showModel = provider.model != null || provider.provider.toLowerCase() != provider.mode.wire;
    final parts = <String>[
      if (showModel) model.toUpperCase(),
      // Stamped modes show the word once — in the stamp.
      if (!provider.mode.needsStamp) mode.toUpperCase(),
      if (duration != null) '${(duration!.inMilliseconds / 1000).toStringAsFixed(1)} s',
      if (at != null) _hhmm(at!.toLocal()),
    ];
    return Wrap(
      spacing: AvaSpace.s3,
      runSpacing: AvaSpace.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          label: l.provenanceSemantics(model, mode),
          child: ExcludeSemantics(
            child: Wrap(
              spacing: AvaSpace.s2,
              children: [
                for (final (i, part) in parts.indexed) ...[
                  if (i > 0) Text('·', style: ava.text.data.copyWith(color: ava.palette.textTertiary)),
                  Text(
                    part,
                    textDirection: dataDirection(part),
                    style: ava.text.data.copyWith(color: ava.palette.iris),
                  ),
                ],
              ],
            ),
          ),
        ),
        ProvenanceStamp(mode: provider.mode),
      ],
    );
  }

  static String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
