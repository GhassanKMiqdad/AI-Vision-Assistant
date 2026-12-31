import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/ava_typography.dart';
import '../theme/tokens.g.dart';
import 'glyphs.dart';
import 'primitives.dart';

/// One row of a contextual action sheet.
class SheetAction {
  const SheetAction(this.id, this.label, this.glyph, {this.danger = false});
  final String id;
  final String label;
  final AvaGlyphKind glyph;
  final bool danger;
}

/// Contextual actions for one item (a session in History or on its detail
/// screen): the same sheet, the same order and wording everywhere.
Future<String?> showActionSheet(BuildContext context, {required String title, required List<SheetAction> actions}) {
  final l = context.l10n;
  return showAvaSheet<String>(
    context,
    semanticLabel: title,
    builder: (context) {
      final ava = AvaTheme.of(context);
      final p = ava.palette;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            key: const ValueKey('action-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s3, AvaSpace.s5, AvaSpace.s3),
                child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ava.text.bodyL.weight(600)),
              ),
              const HairlineDivider(),
              for (final a in actions)
                AvaPressable(
                  key: ValueKey('sheet-${a.id}'),
                  onTap: () => Navigator.of(context).pop(a.id),
                  semanticLabel: a.label,
                  excludeChildSemantics: true,
                  radius: 0,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s5, vertical: AvaSpace.s4),
                    child: Row(
                      children: [
                        AvaGlyph(a.glyph, color: a.danger ? p.danger : p.textPrimary),
                        const SizedBox(width: AvaSpace.s4),
                        Expanded(
                          child: Text(a.label, style: ava.text.body.copyWith(color: a.danger ? p.danger : p.textPrimary)),
                        ),
                      ],
                    ),
                  ),
                ),
              const HairlineDivider(),
              Padding(
                padding: const EdgeInsetsDirectional.all(AvaSpace.s3),
                child: AvaButton.secondary(label: l.cancel, expand: true, onPressed: () => Navigator.of(context).pop()),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Rename dialog; returns the trimmed new title, or `null` when cancelled.
Future<String?> showRenameDialog(BuildContext context, {required String initial}) {
  return showAvaSheet<String>(
    context,
    semanticLabel: context.l10n.renameTitle,
    builder: (context) => _RenameSheet(initial: initial),
  );
}

class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.initial});
  final String initial;
  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _c = TextEditingController(text: widget.initial);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_c.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s3, AvaSpace.s5, AvaSpace.s5),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(l.renameTitle, style: ava.text.title)),
              const SizedBox(height: AvaSpace.s4),
              AvaTextField(
                fieldKey: const ValueKey('rename-field'),
                label: l.renameLabel,
                controller: _c,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                validator: (v) => (v ?? '').trim().isEmpty ? l.authFieldRequired : null,
              ),
              const SizedBox(height: AvaSpace.s4),
              Row(
                children: [
                  Expanded(
                    child: AvaButton.secondary(label: l.cancel, expand: true, onPressed: () => Navigator.of(context).pop()),
                  ),
                  const SizedBox(width: AvaSpace.s3),
                  Expanded(
                    child: AvaButton(key: const ValueKey('rename-save'), label: l.save, expand: true, onPressed: _save),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
