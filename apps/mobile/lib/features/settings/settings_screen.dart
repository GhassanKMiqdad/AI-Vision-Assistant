import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import 'settings_controller.dart';

const _appVersion = '1.0.0';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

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
    final config = ref.watch(appConfigProvider);

    Future<void> setLanguage(AvaLanguage v) async {
      await ctrl.setLanguage(v);
      if (user != null) {
        // Keep the server-side locale in step; failure is non-blocking.
        ref.read(authRepositoryProvider).updateLocale(v).ignore();
      }
    }

    return AvaScaffold(
      topBar: AvaTopBar(leading: const BackGlyphButton(), title: TopBarTitle(l.navSettings)),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s5, AvaSpace.s5, AvaSpace.s8),
        children: [
          Semantics(header: true, child: Text(l.navSettings, style: ava.text.displayL)),
          const SizedBox(height: AvaSpace.s6),
          _Row(
            index: '01',
            label: l.setLanguage,
            child: AvaSegmented<AvaLanguage>(
              semanticLabel: l.setLanguage,
              value: s.language,
              options: [(AvaLanguage.ar, l.langArabic), (AvaLanguage.en, l.langEnglish)],
              onChanged: setLanguage,
            ),
          ),
          _Row(
            index: '02',
            label: l.setTheme,
            child: AvaSegmented<ThemePref>(
              semanticLabel: l.setTheme,
              value: s.theme,
              options: [
                (ThemePref.system, l.themeSystem),
                (ThemePref.obsidian, l.themeObsidian),
                (ThemePref.paper, l.themePaper),
              ],
              onChanged: ctrl.setTheme,
            ),
          ),
          _Row(
            index: '03',
            label: l.setContrast,
            child: AvaSegmented<bool>(
              semanticLabel: l.setContrast,
              value: s.highContrast,
              options: [(false, l.optOff), (true, l.optOn)],
              onChanged: ctrl.setHighContrast,
            ),
          ),
          _Row(
            index: '04',
            label: l.setMotion,
            note: l.settingsMotionNote,
            child: AvaSegmented<MotionPref>(
              semanticLabel: l.setMotion,
              value: s.motion,
              options: [(MotionPref.system, l.themeSystem), (MotionPref.on, l.optOn), (MotionPref.off, l.optOff)],
              onChanged: ctrl.setMotion,
            ),
          ),
          _Row(
            index: '05',
            label: l.setSpeechRate,
            trailing: Text(
              l.speechRateValue(s.speechRate.toStringAsFixed(1)),
              textDirection: TextDirection.ltr,
              style: ava.text.data.copyWith(color: p.ion),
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
                    Text(l.speechSlower, style: ava.text.data.copyWith(color: p.textTertiary)),
                    const Spacer(),
                    Text(l.speechFaster, style: ava.text.data.copyWith(color: p.textTertiary)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AvaSpace.s7),
          SectionLabel(l.sectionAccount),
          const SizedBox(height: AvaSpace.s4),
          if (user != null) ...[
            if (user.displayName != null && user.displayName!.isNotEmpty)
              Text(user.displayName!, style: ava.text.title),
            Text(user.email, style: ava.text.data.copyWith(color: p.textSecondary, fontSize: 13)),
            const SizedBox(height: AvaSpace.s4),
          ],
          Wrap(
            spacing: AvaSpace.s6,
            runSpacing: AvaSpace.s3,
            children: [
              AvaButton.quiet(label: l.signOut, onPressed: _busy ? null : _signOut),
              AvaButton(label: l.deleteAccount, tone: AvaButtonTone.danger, onPressed: _busy ? null : _deleteAccount),
            ],
          ),
          const SizedBox(height: AvaSpace.s7),
          SectionLabel(l.sectionAbout),
          const SizedBox(height: AvaSpace.s3),
          _KeyValue(k: l.aboutVersion, v: _appVersion),
          _KeyValue(k: l.aboutServer, v: config.apiOrigin),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.index, required this.label, required this.child, this.note, this.trailing});
  final String index;
  final String label;
  final Widget child;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(index, style: ava.text.data.copyWith(color: p.textTertiary)),
              const SizedBox(width: AvaSpace.s3),
              Expanded(
                child: Text(ava.text.microCase(label), style: ava.text.micro.copyWith(color: p.textPrimary)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AvaSpace.s3),
          child,
          if (note != null) ...[
            const SizedBox(height: AvaSpace.s2),
            Text(note!, style: ava.text.small.copyWith(color: p.textTertiary)),
          ],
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
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, child: Text(ava.text.microCase(k), style: ava.text.micro)),
          Expanded(
            child: Text(
              v,
              textDirection: TextDirection.ltr,
              style: ava.text.data.copyWith(color: ava.palette.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
