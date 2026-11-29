import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/viewfinder.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../settings/settings_controller.dart';
import 'auth_controller.dart';

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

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
    final expired =
        ref.watch(authControllerProvider).value is SignedOut &&
        (ref.watch(authControllerProvider).value! as SignedOut).expired;
    final origin = ref.watch(appConfigProvider).apiOrigin;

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
            onPressed: () => ref.read(settingsProvider.notifier).setLanguage(otherLang),
          ),
          const SizedBox(width: AvaSpace.s2),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s5, AvaSpace.s5, AvaSpace.s7),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 132),
                      child: Viewfinder(
                        bracket: 14,
                        child: Row(
                          children: [
                            IrisView(state: _busy ? IrisState.armed : IrisState.idle, size: 84),
                            const SizedBox(width: AvaSpace.s5),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final (i, w) in [l.taglineSee, l.taglineUnderstand, l.taglineExplore].indexed)
                                    Text(
                                      '0${i + 1}  ${ava.text.microCase(w)}',
                                      style: ava.text.micro.copyWith(color: i == 0 ? p.textPrimary : p.textTertiary),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AvaSpace.s6),
                    AnimatedSwitcher(
                      duration: context.motion(AvaDurations.base),
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
                      child: Semantics(
                        key: ValueKey(_signUp),
                        header: true,
                        child: Text(_signUp ? l.authSignUpTitle : l.authSignInTitle, style: ava.text.displayL),
                      ),
                    ),
                    const SizedBox(height: AvaSpace.s2),
                    Text(l.authLede, style: ava.text.body.copyWith(color: p.textSecondary)),
                    if (expired && _error == null) ...[
                      const SizedBox(height: AvaSpace.s4),
                      Text(l.errSessionExpired, style: ava.text.small.copyWith(color: p.warning)),
                    ],
                    const SizedBox(height: AvaSpace.s6),
                    if (_signUp) ...[
                      AvaTextField(
                        label: l.authDisplayName,
                        controller: _nameC,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AvaSpace.s5),
                    ],
                    AvaTextField(
                      label: l.authEmail,
                      controller: _emailC,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      validator: (v) => _email.hasMatch((v ?? '').trim()) ? null : l.authEmailInvalid,
                    ),
                    const SizedBox(height: AvaSpace.s5),
                    AvaTextField(
                      label: l.authPassword,
                      controller: _passwordC,
                      obscure: _obscure,
                      textDirection: TextDirection.ltr,
                      autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      validator: (v) {
                        final n = (v ?? '').length;
                        if (!_signUp && n > 0) return null;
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
                    if (_error != null) ...[
                      const SizedBox(height: AvaSpace.s5),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s3),
                          decoration: BoxDecoration(
                            border: BorderDirectional(start: BorderSide(color: p.danger, width: 2)),
                          ),
                          child: Text(
                            describeApiError(l, _error!, origin: origin, credentials: !_signUp),
                            style: ava.text.small.copyWith(color: p.danger),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AvaSpace.s6),
                    AvaButton(
                      label: _busy ? l.authWorking : (_signUp ? l.authSubmitSignUp : l.authSubmitSignIn),
                      busy: _busy,
                      expand: true,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: AvaSpace.s4),
                    Align(
                      alignment: AlignmentDirectional.center,
                      child: AvaButton.quiet(
                        label: _signUp ? l.authSwitchToSignIn : l.authSwitchToSignUp,
                        onPressed: () => setState(() {
                          _signUp = !_signUp;
                          _error = null;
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
