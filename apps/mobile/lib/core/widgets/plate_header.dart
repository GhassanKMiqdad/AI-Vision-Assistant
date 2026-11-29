import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';
import 'notices.dart';
import 'primitives.dart';

String formatPlateNumber(int n) => n.toString().padLeft(3, '0');

String formatStamp(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(l.day)}.${two(l.month)}.${l.year}  ${two(l.hour)}:${two(l.minute)}';
}

/// Atlas plate head: catalogue line in the margin voice (mono), the title in
/// display serif, then provenance.
class PlateHeader extends StatelessWidget {
  const PlateHeader({
    super.key,
    required this.plateNumber,
    required this.sequence,
    required this.kindLabel,
    required this.title,
    required this.date,
    this.provider,
    this.duration,
  });

  final int plateNumber;

  /// Which reading of this plate (1-based), printed as `PL. 417 · 02`.
  final int sequence;
  final String kindLabel;
  final String title;
  final DateTime date;
  final ProviderRef? provider;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final l = context.l10n;
    final p = ava.palette;
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AvaSpace.s3,
              runSpacing: AvaSpace.s1,
              children: [
                Wrap(
                  spacing: AvaSpace.s3,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Text(
                      '${l.plateNumber(formatPlateNumber(plateNumber))} · ${sequence.toString().padLeft(2, '0')}',
                      style: ava.text.data.copyWith(color: p.textPrimary),
                    ),
                    Text(ava.text.microCase(kindLabel), style: ava.text.micro.copyWith(color: p.lumen)),
                  ],
                ),
                Text(formatStamp(date), style: ava.text.data.copyWith(color: p.textTertiary)),
              ],
            ),
          ),
          const SizedBox(height: AvaSpace.s3),
          Semantics(header: true, child: Text(title, style: ava.text.displayL)),
          if (provider != null) ...[
            const SizedBox(height: AvaSpace.s3),
            ProvenanceLine(provider: provider!, duration: duration),
          ],
          const SizedBox(height: AvaSpace.s4),
          const HairlineDivider(strong: true),
        ],
      ),
    );
  }
}
