import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/primitives.dart';
import '../../data/providers.dart';
import 'auth_controller.dart';

/// Start-up could not reach the server (R04). The stored sign-in is kept;
/// nothing private is shown until the session is confirmed.
class RestoreScreen extends ConsumerWidget {
  const RestoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final auth = ref.watch(authControllerProvider).value;
    final state = auth is RestoreUnavailable ? auth : null;
    final ctrl = ref.read(authControllerProvider.notifier);
    final origin = ref.watch(appConfigProvider).apiOrigin;
    final retrying = state?.retrying ?? false;

    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AvaLayout.formMax),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: IrisView(state: retrying ? IrisState.analysing : IrisState.error, size: 64, showStatus: true),
                  ),
                  const SizedBox(height: AvaSpace.s5),
                  Semantics(header: true, child: Text(l.restoreTitle, style: ava.text.displayM)),
                  const SizedBox(height: AvaSpace.s3),
                  Text(l.restoreBody, style: ava.text.body.copyWith(color: p.textSecondary)),
                  if (state != null) ...[
                    const SizedBox(height: AvaSpace.s4),
                    AvaMessage(tone: MessageTone.warning, text: describeApiError(l, state.error, origin: origin)),
                  ],
                  const SizedBox(height: AvaSpace.s5),
                  AvaButton(
                    key: const ValueKey('restore-retry'),
                    label: retrying ? l.authWorking : l.restoreRetry,
                    glyph: AvaGlyphKind.retry,
                    busy: retrying,
                    large: true,
                    expand: true,
                    onPressed: ctrl.retryRestore,
                  ),
                  const SizedBox(height: AvaSpace.s3),
                  AvaButton.secondary(
                    key: const ValueKey('restore-forget'),
                    label: l.restoreForget,
                    semanticHint: l.restoreForgetHint,
                    expand: true,
                    onPressed: retrying ? null : ctrl.forgetStoredSession,
                  ),
                  const SizedBox(height: AvaSpace.s2),
                  Text(l.restoreForgetHint, style: ava.text.small, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
