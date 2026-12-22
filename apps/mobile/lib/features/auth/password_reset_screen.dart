import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'auth_screen.dart' show emailPattern;

/// Password recovery through the real backend flow (API v1.2):
/// `POST /auth/password-reset/request` then `…/confirm` with the code.
///
/// Honesty rules: it never says a message was *sent* without a `202`; with
/// `delivery: outbox` it says plainly the message was saved on a development
/// server and not delivered; with mail disabled it explains and disables.
class PasswordResetScreen extends ConsumerStatefulWidget {
  const PasswordResetScreen({super.key});

  @override
  ConsumerState<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends ConsumerState<PasswordResetScreen> {
  final _requestForm = GlobalKey<FormState>();
  final _confirmForm = GlobalKey<FormState>();
  final _emailC = TextEditingController();
  final _codeC = TextEditingController();
  final _passwordC = TextEditingController();

  bool _requesting = false;
  bool _confirming = false;
  bool _showCode = false;
  bool _obscure = true;
  bool _done = false;
  RecoveryAccepted? _accepted;
  String? _acceptedFor;
  ApiException? _requestError;
  ApiException? _confirmError;

  @override
  void dispose() {
    _emailC.dispose();
    _codeC.dispose();
    _passwordC.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    if (_requesting || !(_requestForm.currentState?.validate() ?? false)) return;
    setState(() {
      _requesting = true;
      _requestError = null;
      _accepted = null;
    });
    try {
      final email = _emailC.text.trim();
      final res = await ref.read(authRepositoryProvider).requestPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _accepted = res;
        _acceptedFor = email;
        _showCode = true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _requestError = e);
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _confirm() async {
    if (_confirming || !(_confirmForm.currentState?.validate() ?? false)) return;
    setState(() {
      _confirming = true;
      _confirmError = null;
    });
    try {
      await ref.read(authRepositoryProvider).confirmPasswordReset(token: _codeC.text, password: _passwordC.text);
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _confirmError = e);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  String _describe(AppLocalizations l, ApiException e, {bool confirm = false}) {
    if (e.code == ApiErrorCode.providerUnavailable) return l.mailDisabled;
    if (confirm && (e.code == ApiErrorCode.badRequest || e.code == ApiErrorCode.notFound)) return l.resetCodeRejected;
    return describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final delivery = ref.watch(capabilitiesProvider).value?.emailDelivery;
    final disabled = delivery == EmailDelivery.disabled;

    Widget accepted() {
      final a = _accepted!;
      final email = ltr(_acceptedFor ?? '');
      return a.delivery == EmailDelivery.outbox
          ? AvaMessage(
              key: const ValueKey('reset-outbox'),
              tone: MessageTone.warning,
              text: l.resetSavedOutbox(email),
            )
          : AvaMessage(key: const ValueKey('reset-sent'), tone: MessageTone.success, text: l.resetSentSmtp(email));
    }

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: GlyphButton(
          glyph: AvaGlyphKind.back,
          label: l.resetBackToSignIn,
          onPressed: () => context.canPop() ? context.pop() : context.go(Routes.auth),
        ),
        title: TopBarTitle(l.resetTitle),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s5, AvaSpace.s4, AvaSpace.s7),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AvaLayout.formMax),
            child: _done
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AvaMessage(key: const ValueKey('reset-done'), tone: MessageTone.success, text: l.resetDone),
                      const SizedBox(height: AvaSpace.s5),
                      AvaButton(
                        label: l.resetBackToSignIn,
                        large: true,
                        expand: true,
                        onPressed: () => context.go(Routes.auth),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(header: true, child: Text(l.resetTitle, style: ava.text.displayM)),
                      if (!disabled) ...[
                        const SizedBox(height: AvaSpace.s2),
                        Text(l.resetLede, style: ava.text.body.copyWith(color: p.textSecondary)),
                      ],
                      const SizedBox(height: AvaSpace.s5),
                      if (disabled)
                        AvaMessage(key: const ValueKey('reset-disabled'), tone: MessageTone.warning, text: l.mailDisabled)
                      else
                        Form(
                          key: _requestForm,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AvaTextField(
                                  fieldKey: const ValueKey('reset-email'),
                                  label: l.authEmail,
                                  controller: _emailC,
                                  keyboardType: TextInputType.emailAddress,
                                  textDirection: TextDirection.ltr,
                                  autocorrect: false,
                                  autofillHints: const [AutofillHints.email],
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) => _request(),
                                  validator: (v) {
                                    final t = (v ?? '').trim();
                                    if (t.isEmpty) return l.authFieldRequired;
                                    return emailPattern.hasMatch(t) ? null : l.authEmailInvalid;
                                  },
                                ),
                                if (_requestError != null) ...[
                                  const SizedBox(height: AvaSpace.s3),
                                  AvaMessage(
                                    key: const ValueKey('reset-error'),
                                    tone: MessageTone.danger,
                                    text: _describe(l, _requestError!),
                                  ),
                                ],
                                if (_accepted != null) ...[const SizedBox(height: AvaSpace.s3), accepted()],
                                const SizedBox(height: AvaSpace.s4),
                                AvaButton(
                                  key: const ValueKey('reset-request'),
                                  label: _requesting ? l.authWorking : l.resetSubmit,
                                  glyph: AvaGlyphKind.mail,
                                  busy: _requesting,
                                  large: true,
                                  expand: true,
                                  onPressed: _request,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (!disabled) ...[
                        const SizedBox(height: AvaSpace.s5),
                        const HairlineDivider(),
                        const SizedBox(height: AvaSpace.s2),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: AvaButton.quiet(
                            key: const ValueKey('reset-have-code'),
                            label: l.resetHaveCode,
                            glyph: _showCode ? AvaGlyphKind.collapse : AvaGlyphKind.expand,
                            onPressed: () => setState(() => _showCode = !_showCode),
                          ),
                        ),
                        if (_showCode)
                          Form(
                            key: _confirmForm,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: AvaSpace.s3),
                                AvaTextField(
                                  fieldKey: const ValueKey('reset-code'),
                                  label: l.resetCodeLabel,
                                  helper: l.resetCodeHelp,
                                  controller: _codeC,
                                  textDirection: TextDirection.ltr,
                                  autocorrect: false,
                                  autofillHints: const [AutofillHints.oneTimeCode],
                                  textInputAction: TextInputAction.next,
                                  validator: (v) {
                                    final t = (v ?? '').trim();
                                    if (t.isEmpty) return l.authFieldRequired;
                                    return t.length < 20 ? l.resetCodeInvalid : null;
                                  },
                                ),
                                const SizedBox(height: AvaSpace.s4),
                                AvaTextField(
                                  fieldKey: const ValueKey('reset-password'),
                                  label: l.resetNewPassword,
                                  controller: _passwordC,
                                  obscure: _obscure,
                                  textDirection: TextDirection.ltr,
                                  autofillHints: const [AutofillHints.newPassword],
                                  helper: l.authPasswordLength(PasswordRules.min, PasswordRules.max),
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _confirm(),
                                  validator: (v) {
                                    final n = (v ?? '').length;
                                    return n >= PasswordRules.min && n <= PasswordRules.max
                                        ? null
                                        : l.authPasswordLength(PasswordRules.min, PasswordRules.max);
                                  },
                                  suffix: GlyphButton(
                                    glyph: _obscure ? AvaGlyphKind.eye : AvaGlyphKind.eyeOff,
                                    label: _obscure ? l.authShowPassword : l.authHidePassword,
                                    color: p.textSecondary,
                                    onPressed: () => setState(() => _obscure = !_obscure),
                                  ),
                                ),
                                if (_confirmError != null) ...[
                                  const SizedBox(height: AvaSpace.s3),
                                  AvaMessage(
                                    key: const ValueKey('reset-confirm-error'),
                                    tone: MessageTone.danger,
                                    text: _describe(l, _confirmError!, confirm: true),
                                  ),
                                ],
                                const SizedBox(height: AvaSpace.s4),
                                AvaButton.secondary(
                                  key: const ValueKey('reset-confirm'),
                                  label: _confirming ? l.authWorking : l.resetConfirmSubmit,
                                  busy: _confirming,
                                  expand: true,
                                  onPressed: _confirm,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
