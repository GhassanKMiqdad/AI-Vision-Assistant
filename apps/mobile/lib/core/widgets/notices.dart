import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/ava_typography.dart';
import '../theme/tokens.g.dart';
import 'glyphs.dart';
import 'iris_view.dart';
import 'primitives.dart';

enum NoticeKind { empty, loading, error }

/// Empty / loading / error states. No skeleton shimmer pretending data
/// exists: a small iris in the matching state, a plain title and text, and
/// the next step as a real button. Errors sit on a danger-tinted panel.
class StateNotice extends StatelessWidget {
  const StateNotice({
    super.key,
    required this.kind,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.secondary,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.compact = false,
  });

  final NoticeKind kind;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Small technical line (request id).
  final String? secondary;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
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
    final error = kind == NoticeKind.error;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            IrisView(state: iris, size: compact ? 28 : 36),
            const SizedBox(width: AvaSpace.s3),
            Expanded(
              child: Text(title, style: (compact ? ava.text.bodyL : ava.text.title).weight(600)),
            ),
          ],
        ),
        if (body != null) ...[
          const SizedBox(height: AvaSpace.s2),
          Text(body!, style: ava.text.body.copyWith(color: error ? p.textPrimary : p.textSecondary)),
        ],
        if (secondary != null) ...[
          const SizedBox(height: AvaSpace.s2),
          Text(secondary!, style: ava.text.data.copyWith(color: p.textSecondary)),
        ],
        if ((actionLabel != null && onAction != null) || (secondaryActionLabel != null && onSecondaryAction != null)) ...[
          const SizedBox(height: AvaSpace.s4),
          Wrap(
            spacing: AvaSpace.s3,
            runSpacing: AvaSpace.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (actionLabel != null && onAction != null)
                AvaButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  glyph: error ? AvaGlyphKind.retry : null,
                ),
              if (secondaryActionLabel != null && onSecondaryAction != null)
                AvaButton.secondary(label: secondaryActionLabel!, onPressed: onSecondaryAction),
            ],
          ),
        ],
      ],
    );
    return Semantics(
      container: true,
      liveRegion: kind != NoticeKind.empty,
      child: switch (kind) {
        NoticeKind.empty => Padding(padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2), child: content),
        NoticeKind.loading => AvaPanel(child: content),
        NoticeKind.error => AvaPanel(color: p.dangerSubtle, borderColor: p.danger.withValues(alpha: 0.6), child: content),
      },
    );
  }
}

/// What the configured vision provider can honestly claim right now.
(MessageTone, String, String)? visionNotice(AppLocalizations l, Capabilities? capabilities, {required bool offline}) {
  if (offline) return (MessageTone.warning, l.restoreTitle, l.capOffline);
  final vision = capabilities?.vision;
  if (vision == null) return null;
  return switch (vision.mode) {
    ProviderMode.basic => (MessageTone.warning, l.capBasicTitle, l.capBasicBody),
    ProviderMode.demo => (MessageTone.warning, l.capDemoTitle, l.capDemoBody),
    ProviderMode.unavailable => (MessageTone.warning, l.capUnavailableTitle, l.capUnavailableBody),
    ProviderMode.live => switch (vision.health) {
      ProviderHealth.unverified => (MessageTone.info, l.capUnverifiedTitle, l.capUnverifiedBody),
      ProviderHealth.unreachable => (MessageTone.warning, l.capUnreachableTitle, l.capUnreachableBody),
      _ => null,
    },
  };
}

/// Shown whenever vision is not verifiably live: the honesty contract made
/// visible (basic / demo / unavailable, configured-but-unverified, or
/// unreachable).
class CapabilityBanner extends StatelessWidget {
  const CapabilityBanner({super.key, required this.capabilities, this.offline = false});

  final Capabilities? capabilities;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final notice = visionNotice(l, capabilities, offline: offline);
    if (notice == null) return const SizedBox.shrink();
    final note = offline ? null : capabilities?.vision.note;
    final (tone, title, body) = notice;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s3, AvaSpace.s4, 0),
      child: AvaMessage(
        tone: tone,
        title: ava.text.microCase(title),
        text: note == null || note.isEmpty ? body : '$body\n$note',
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
