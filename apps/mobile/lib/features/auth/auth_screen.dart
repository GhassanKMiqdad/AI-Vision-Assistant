import 'package:flutter/services.dart' show TextInput;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../settings/settings_controller.dart';
import 'auth_controller.dart';

final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Sign in / create account. Compact branding, a readable form with
/// autofill, field-level errors, and the recovery entry point when (and only
/// when) the server can send account e-mail.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();
  final _nameC = TextEditingController();
  bool _signUp = false;
  bool _obscure = true;
  bool _busy = false;
  ApiException? _error;

  @override
  void dispose() {
    _emailC.dispose();
    _passwordC.dispose();
    _nameC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    try {
      if (_signUp) {
        await auth.signUp(_emailC.text, _passwordC.text, displayName: _nameC.text);
      } else {
        await auth.signIn(_emailC.text, _passwordC.text);
      }
      TextInput.finishAutofillContext();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final settings = ref.watch(settingsProvider);
    final authValue = ref.watch(authControllerProvider).value;
    final expired = authValue is SignedOut && authValue.expired;
    final origin = ref.watch(appConfigProvider).apiOrigin;
    final delivery = ref.watch(capabilitiesProvider).value?.emailDelivery;
    final otherLang = settings.language == AvaLanguage.ar ? AvaLanguage.en : AvaLanguage.ar;

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: const Padding(
          padding: EdgeInsetsDirectional.only(start: AvaSpace.s2),
          child: BrandMark(),
        ),
        actions: [
          AvaButton.quiet(
            label: otherLang == AvaLanguage.ar ? l.langArabic : l.langEnglish,
            glyph: AvaGlyphKind.language,
            onPressed: () => ref.read(settingsProvider.notifier).setLanguage(otherLang),
          ),
          const SizedBox(width: AvaSpace.s2),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s6, AvaSpace.s4, AvaSpace.s7),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AvaLayout.formMax),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: context.motion(AvaDurations.base),
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
                      child: Semantics(
                        key: ValueKey(_signUp),
                        header: true,
                        child: Text(_signUp ? l.authSignUpTitle : l.authSignInTitle, style: ava.text.displayM),
                      ),
                    ),
                    const SizedBox(height: AvaSpace.s2),
                    Text(l.authLede, style: ava.text.body.copyWith(color: p.textSecondary)),
                    if (expired && _error == null) ...[
                      const SizedBox(height: AvaSpace.s4),
                      AvaMessage(tone: MessageTone.warning, text: l.errSessionExpired),
                    ],
                    const SizedBox(height: AvaSpace.s5),
                    if (_signUp) ...[
                      AvaTextField(
                        label: l.authDisplayName,
                        controller: _nameC,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AvaSpace.s4),
                    ],
                    AvaTextField(
                      fieldKey: const ValueKey('auth-email'),
                      label: l.authEmail,
                      controller: _emailC,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email, AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return l.authFieldRequired;
                        return emailPattern.hasMatch(t) ? null : l.authEmailInvalid;
                      },
                    ),
                    const SizedBox(height: AvaSpace.s4),
                    AvaTextField(
                      fieldKey: const ValueKey('auth-password'),
                      label: l.authPassword,
                      controller: _passwordC,
                      obscure: _obscure,
                      textDirection: TextDirection.ltr,
                      autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      helper: _signUp ? l.authPasswordLength(PasswordRules.min, PasswordRules.max) : null,
                      onSubmitted: (_) => _submit(),
                      validator: (v) {
                        final n = (v ?? '').length;
                        if (n == 0) return l.authFieldRequired;
                        if (!_signUp) return null;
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
                    if (!_signUp) ...[
                      const SizedBox(height: AvaSpace.s1),
                      if (delivery == EmailDelivery.disabled)
                        Padding(
                          key: const ValueKey('reset-unavailable'),
                          padding: const EdgeInsetsDirectional.only(top: AvaSpace.s2),
                          child: Text(l.authResetUnavailable, style: ava.text.small),
                        )
                      else
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: AvaButton.quiet(
                            key: const ValueKey('auth-forgot'),
                            label: l.authForgot,
                            onPressed: _busy ? null : () => context.push(Routes.passwordReset),
                          ),
                        ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AvaSpace.s4),
                      AvaMessage(
                        key: const ValueKey('auth-error'),
                        tone: MessageTone.danger,
                        text: describeApiError(l, _error!, origin: origin, credentials: !_signUp),
                      ),
                    ],
                    const SizedBox(height: AvaSpace.s5),
                    AvaButton(
                      key: const ValueKey('auth-submit'),
                      label: _busy ? l.authWorking : (_signUp ? l.authSubmitSignUp : l.authSubmitSignIn),
                      busy: _busy,
                      expand: true,
                      large: true,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: AvaSpace.s3),
                    Align(
                      alignment: AlignmentDirectional.center,
                      child: AvaButton.quiet(
                        label: _signUp ? l.authSwitchToSignIn : l.authSwitchToSignUp,
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _signUp = !_signUp;
                                _error = null;
                                _form.currentState?.reset();
                              }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
