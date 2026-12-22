import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/ava_typography.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/plate_header.dart' show formatStamp;
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import 'settings_controller.dart';

const _appVersion = '1.0.0';

/// Settings in groups: Appearance · Language · Accessibility · Account
/// (verification, sign out) · Delete account (explicit) · About, with the
/// technical diagnostics behind an optional details area.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;
  bool _diagnostics = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await ref.read(authControllerProvider.notifier).signOut();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _deleteAccount() async {
    final l = context.l10n;
    final ok = await showAvaConfirm(
      context,
      title: l.deleteAccountTitle,
      body: l.deleteAccountBody,
      confirm: l.deleteAccountConfirm,
      cancel: l.cancel,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount();
    } on ApiException catch (e) {
      if (mounted) {
        showAvaToast(context, describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final auth = ref.watch(authControllerProvider).value;
    final user = auth is SignedIn ? auth.user : null;

    Future<void> setLanguage(AvaLanguage v) async {
      await ctrl.setLanguage(v);
      if (user != null) {
        // Keep the server-side locale in step; failure is non-blocking.
        ref.read(authRepositoryProvider).updateLocale(v).ignore();
      }
    }

    return AvaScaffold(
      topBar: AvaTopBar(
        title: Padding(
          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s2),
          child: TopBarTitle(l.navSettings),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final gutter = c.maxWidth >= AvaBreakpoint.medium ? AvaLayout.gutterMedium : AvaLayout.gutterCompact;
          final side = c.maxWidth > AvaLayout.readingMax + 2 * gutter ? (c.maxWidth - AvaLayout.readingMax) / 2 : gutter;
          return ListView(
            padding: EdgeInsetsDirectional.fromSTEB(side, AvaSpace.s4, side, AvaSpace.s7),
            children: [
              _Group(
                title: l.secAppearance,
                children: [
                  _Setting(
                    label: l.setTheme,
                    child: AvaSegmented<ThemePref>(
                      semanticLabel: l.setTheme,
                      value: s.theme,
                      expand: true,
                      options: [
                        (ThemePref.system, l.themeSystem),
                        (ThemePref.obsidian, l.themeObsidian),
                        (ThemePref.paper, l.themePaper),
                      ],
                      onChanged: ctrl.setTheme,
                    ),
                  ),
                  _Setting(
                    label: l.setContrast,
                    note: l.contrastNote,
                    child: AvaSegmented<bool>(
                      semanticLabel: l.setContrast,
                      value: s.highContrast,
                      expand: true,
                      options: [(false, l.optOff), (true, l.optOn)],
                      onChanged: ctrl.setHighContrast,
                    ),
                  ),
                ],
              ),
              _Group(
                title: l.secLanguage,
                children: [
                  _Setting(
                    label: l.setLanguage,
                    child: AvaSegmented<AvaLanguage>(
                      semanticLabel: l.setLanguage,
                      value: s.language,
                      expand: true,
                      options: [(AvaLanguage.ar, l.langArabic), (AvaLanguage.en, l.langEnglish)],
                      onChanged: setLanguage,
                    ),
                  ),
                ],
              ),
              _Group(
                title: l.secAccessibility,
                children: [
                  _Setting(
                    label: l.setMotion,
                    note: l.settingsMotionNote,
                    child: AvaSegmented<MotionPref>(
                      semanticLabel: l.setMotion,
                      value: s.motion,
                      expand: true,
                      options: [(MotionPref.system, l.themeSystem), (MotionPref.on, l.optOn), (MotionPref.off, l.optOff)],
                      onChanged: ctrl.setMotion,
                    ),
                  ),
                  _Setting(
                    label: l.setSpeechRate,
                    note: l.speechNote,
                    trailing: Text(
                      l.speechRateValue(s.speechRate.toStringAsFixed(1)),
                      textDirection: TextDirection.ltr,
                      style: ava.text.label.weight(600).copyWith(color: p.ion),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DetentSlider(
                          value: s.speechRate,
                          steps: speechRateSteps,
                          semanticLabel: l.setSpeechRate,
                          format: (v) => l.speechRateValue(v.toStringAsFixed(1)),
                          onChanged: ctrl.setSpeechRate,
                        ),
                        Row(
                          children: [
                            Text(l.speechSlower, style: ava.text.small),
                            const Spacer(),
                            Text(l.speechFaster, style: ava.text.small),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _Group(
                title: l.sectionAccount,
                children: [
                  if (user != null) _AccountRow(user: user),
                  _Setting(
                    label: l.signOut,
                    note: l.signOutBody,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AvaButton.secondary(
                        key: const ValueKey('settings-sign-out'),
                        label: l.signOut,
                        onPressed: _busy ? null : _signOut,
                      ),
                    ),
                  ),
                ],
              ),
              _Group(
                title: l.dangerZone,
                danger: true,
                children: [
                  _Setting(
                    label: l.deleteAccount,
                    note: l.deleteAccountBodyShort,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AvaButton(
                        key: const ValueKey('settings-delete-account'),
                        label: l.deleteAccount,
                        glyph: AvaGlyphKind.trash,
                        tone: AvaButtonTone.danger,
                        onPressed: _busy ? null : _deleteAccount,
                      ),
                    ),
                  ),
                ],
              ),
              _Group(
                title: l.sectionAbout,
                children: [
                  _KeyValue(k: l.aboutVersion, v: _appVersion),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AvaButton.quiet(
                      key: const ValueKey('settings-diagnostics'),
                      label: _diagnostics ? l.diagHide : l.diagShow,
                      glyph: _diagnostics ? AvaGlyphKind.collapse : AvaGlyphKind.expand,
                      onPressed: () => setState(() => _diagnostics = !_diagnostics),
                    ),
                  ),
                  AnimatedSize(
                    duration: context.motion(AvaDurations.base),
                    alignment: AlignmentDirectional.topStart,
                    child: _diagnostics ? const _Diagnostics() : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// E-mail, verification status, and the real verification flow (v1.2).
class _AccountRow extends ConsumerStatefulWidget {
  const _AccountRow({required this.user});
  final User user;

  @override
  ConsumerState<_AccountRow> createState() => _AccountRowState();
}

class _AccountRowState extends ConsumerState<_AccountRow> {
  bool _sending = false;
  bool _confirming = false;
  bool _showCode = false;
  RecoveryAccepted? _accepted;
  ApiException? _error;
  bool _verified = false;
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
      _accepted = null;
    });
    try {
      final r = await ref.read(authRepositoryProvider).requestEmailVerification();
      if (mounted) setState(() => _accepted = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirm() async {
    if (_code.text.trim().length < 20) {
      setState(() => _error = const ApiException(code: ApiErrorCode.validationError, message: ''));
      return;
    }
    setState(() {
      _confirming = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).confirmEmailVerification(_code.text);
      await ref.read(authControllerProvider.notifier).refreshUser();
      if (mounted) setState(() => _verified = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  String _describe(AppLocalizations l, ApiException e) {
    if (e.code == ApiErrorCode.providerUnavailable) return l.mailDisabled;
    if (e.code == ApiErrorCode.validationError && e.message.isEmpty) return l.resetCodeInvalid;
    if (e.code == ApiErrorCode.badRequest) return l.resetCodeRejected;
    return describeApiError(l, e, origin: ref.read(appConfigProvider).apiOrigin);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final user = widget.user;
    final delivery = ref.watch(capabilitiesProvider).value?.emailDelivery;
    final verified = user.emailVerified || _verified;
    return _Setting(
      label: l.authEmail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (user.displayName != null && user.displayName!.isNotEmpty) Text(user.displayName!, style: ava.text.bodyL.weight(600)),
          Wrap(
            spacing: AvaSpace.s3,
            runSpacing: AvaSpace.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(user.email, textDirection: TextDirection.ltr, style: ava.text.body),
              Container(
                key: ValueKey(verified ? 'email-verified' : 'email-unverified'),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: 2),
                decoration: BoxDecoration(
                  color: verified ? p.successSubtle : p.warningSubtle,
                  borderRadius: BorderRadius.circular(AvaRadius.round),
                  border: Border.all(color: (verified ? p.success : p.warning).withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AvaGlyph(verified ? AvaGlyphKind.check : AvaGlyphKind.info, size: 14, color: verified ? p.success : p.warning),
                    const SizedBox(width: AvaSpace.s1),
                    Text(verified ? l.emailVerified : l.emailNotVerified, style: ava.text.label.copyWith(fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          if (!verified) ...[
            const SizedBox(height: AvaSpace.s3),
            if (delivery == EmailDelivery.disabled)
              Text(l.verifyUnavailable, key: const ValueKey('verify-unavailable'), style: ava.text.small)
            else ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AvaButton.secondary(
                  key: const ValueKey('verify-send'),
                  label: _sending ? l.authWorking : l.sendVerification,
                  glyph: AvaGlyphKind.mail,
                  busy: _sending,
                  onPressed: _send,
                ),
              ),
              if (_accepted != null) ...[
                const SizedBox(height: AvaSpace.s2),
                _accepted!.delivery == EmailDelivery.outbox
                    ? AvaMessage(
                        key: const ValueKey('verify-outbox'),
                        tone: MessageTone.warning,
                        text: l.verificationSavedOutbox,
                      )
                    : AvaMessage(
                        key: const ValueKey('verify-sent'),
                        tone: MessageTone.success,
                        text: l.verificationSentSmtp(ltr(user.email)),
                      ),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AvaButton.quiet(
                  label: l.verifyHaveCode,
                  glyph: _showCode ? AvaGlyphKind.collapse : AvaGlyphKind.expand,
                  onPressed: () => setState(() => _showCode = !_showCode),
                ),
              ),
              if (_showCode) ...[
                AvaTextField(
                  label: l.verifyCodeLabel,
                  controller: _code,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.oneTimeCode],
                ),
                const SizedBox(height: AvaSpace.s2),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AvaButton(label: l.verifySubmit, busy: _confirming, onPressed: _confirm),
                ),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: AvaSpace.s2),
              AvaMessage(tone: MessageTone.danger, text: _describe(l, _error!)),
            ],
          ] else if (_verified) ...[
            const SizedBox(height: AvaSpace.s2),
            AvaMessage(tone: MessageTone.success, text: l.verifyDone),
          ],
        ],
      ),
    );
  }
}

class _Diagnostics extends ConsumerWidget {
  const _Diagnostics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final caps = ref.watch(capabilitiesProvider);
    final config = ref.watch(appConfigProvider);
    String health(ProviderStatus s) {
      final mode = switch (s.mode) {
        ProviderMode.live => l.modeLive,
        ProviderMode.basic => l.modeBasic,
        ProviderMode.demo => l.modeDemo,
        ProviderMode.unavailable => l.capUnavailableTitle,
      };
      final model = s.model == null ? '' : ' · ${s.model}';
      final checked = s.checkedAt == null ? '' : ' (${l.healthChecked(formatStamp(s.checkedAt!))})';
      return switch (s.health) {
        ProviderHealth.notLive => '$mode$model',
        ProviderHealth.verified => '$mode$model · ${l.healthVerified}$checked',
        ProviderHealth.unverified => '$mode$model · ${l.healthUnverified}',
        ProviderHealth.unreachable => '$mode$model · ${l.healthUnreachable}$checked',
      };
    }

    final c = caps.value;
    return Column(
      key: const ValueKey('diagnostics'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KeyValue(k: l.aboutServer, v: config.apiOrigin),
        if (c == null)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AvaSpace.s1),
            child: Text(l.diagUnreachable, style: ava.text.small),
          )
        else ...[
          _KeyValue(k: l.diagVision, v: health(c.vision)),
          _KeyValue(k: l.diagOcr, v: health(c.ocr)),
          _KeyValue(k: l.diagAgent, v: health(c.agent)),
          _KeyValue(
            k: l.diagMail,
            v: switch (c.emailDelivery) {
              EmailDelivery.outbox => l.mailOutbox,
              EmailDelivery.smtp => l.mailSmtp,
              EmailDelivery.disabled => l.mailOff,
            },
          ),
        ],
      ],
    );
  }
}

/// A titled group of settings on one grouping surface.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children, this.danger = false});
  final String title;
  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AvaSpace.s1, bottom: AvaSpace.s2),
            child: Semantics(
              header: true,
              child: Text(title, style: ava.text.label.weight(600).copyWith(color: danger ? p.danger : p.textSecondary)),
            ),
          ),
          AvaPanel(
            radius: AvaRadius.panel,
            borderColor: danger ? p.danger.withValues(alpha: 0.5) : null,
            padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s4, AvaSpace.s1, AvaSpace.s4, AvaSpace.s1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in children.indexed) ...[if (i > 0) const HairlineDivider(), c],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({required this.label, required this.child, this.note, this.trailing});
  final String label;
  final Widget child;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: ava.text.body.weight(600))),
              ?trailing,
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note!, style: ava.text.small),
          ],
          const SizedBox(height: AvaSpace.s3),
          child,
        ],
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({required this.k, required this.v});
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(k, style: ava.text.small)),
          const SizedBox(width: AvaSpace.s3),
          Expanded(
            flex: 3,
            child: Text(v, textDirection: dataDirection(v), style: ava.text.body.copyWith(color: ava.palette.textPrimary)),
          ),
        ],
      ),
    );
  }
}
