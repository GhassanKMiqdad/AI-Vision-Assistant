import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/primitives.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

/// Hands a downloaded file to the platform (share sheet / save). A seam so
/// tests can observe exports without a platform channel.
abstract interface class FileSharer {
  Future<void> share(ExportedFile file, {Rect? origin});
}

class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer();

  @override
  Future<void> share(ExportedFile file, {Rect? origin}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(file.bytes, mimeType: file.mimeType, name: file.filename, length: file.bytes.length)],
        fileNameOverrides: [file.filename],
        subject: file.filename,
        sharePositionOrigin: origin,
      ),
    );
  }
}

final fileSharerProvider = Provider<FileSharer>((ref) => const SharePlusFileSharer());

/// Export via `GET /sessions/{id}/export` (txt | md | json), then share or
/// save the server's file. [origin] anchors the iPad share popover.
Future<void> showExportSheet(BuildContext context, {required String sessionId, String? analysisId, Rect? origin}) {
  return showAvaSheet<void>(
    context,
    semanticLabel: context.l10n.exportTitle,
    builder: (_) => _ExportSheet(sessionId: sessionId, analysisId: analysisId, origin: origin),
  );
}

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet({required this.sessionId, required this.analysisId, required this.origin});
  final String sessionId;
  final String? analysisId;
  final Rect? origin;

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  ExportFormat? _busy;
  String? _error;

  Future<void> _export(ExportFormat format) async {
    if (_busy != null) return;
    final l = context.l10n;
    setState(() {
      _busy = format;
      _error = null;
    });
    try {
      final file = await ref
          .read(sessionRepositoryProvider)
          .export(widget.sessionId, format, analysisId: widget.analysisId);
      if (!mounted) return;
      final sharer = ref.read(fileSharerProvider);
      Navigator.of(context).pop();
      await sharer.share(file, origin: widget.origin);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = null;
        _error = l.exportFailed(describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final options = [
      (ExportFormat.txt, 'TXT', l.exportTxt),
      (ExportFormat.md, 'MD', l.exportMd),
      (ExportFormat.json, 'JSON', l.exportJson),
    ];
    return SingleChildScrollView(
      key: const ValueKey('export-sheet'),
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s4, AvaSpace.s5, AvaSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AvaGlyph(AvaGlyphKind.share, size: 18, color: p.textPrimary),
              const SizedBox(width: AvaSpace.s3),
              Expanded(
                child: Semantics(header: true, child: Text(l.exportTitle, style: ava.text.displayM)),
              ),
            ],
          ),
          const SizedBox(height: AvaSpace.s2),
          Text(l.exportBody, style: ava.text.small),
          const SizedBox(height: AvaSpace.s4),
          const HairlineDivider(),
          for (final (format, token, label) in options)
            AvaPressable(
              key: ValueKey('export-${format.wire}'),
              onTap: _busy == null ? () => _export(format) : null,
              semanticLabel: '$label, $token',
              excludeChildSemantics: true,
              radius: 0,
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.hairline)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(
                        token,
                        textDirection: TextDirection.ltr,
                        style: ava.text.data.copyWith(color: p.ion, fontSize: 13),
                      ),
                    ),
                    Expanded(child: Text(label, style: ava.text.label)),
                    if (_busy == format)
                      Text(ava.text.microCase(l.exportPreparing), style: ava.text.micro.copyWith(color: p.lumen))
                    else
                      AvaGlyph(AvaGlyphKind.chevron, size: 16, color: p.textTertiary),
                  ],
                ),
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: AvaSpace.s3),
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: ava.text.small.copyWith(color: p.danger)),
            ),
          ],
        ],
      ),
    );
  }
}
