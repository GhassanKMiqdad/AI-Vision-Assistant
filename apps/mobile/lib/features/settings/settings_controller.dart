import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';

enum ThemePref { system, obsidian, paper }

enum MotionPref { system, on, off }

class AppSettings {
  const AppSettings({
    this.language = AvaLanguage.ar,
    this.theme = ThemePref.system,
    this.highContrast = false,
    this.motion = MotionPref.system,
    this.speechRate = 1.0,
  });

  final AvaLanguage language;
  final ThemePref theme;
  final bool highContrast;
  final MotionPref motion;

  /// Multiplier around the platform's normal rate (0.6× – 1.4×).
  final double speechRate;

  Locale get locale => Locale(language.wire);

  /// Resolves the reduced-motion preference against the platform flag.
  bool reduceMotion({required bool platformDisablesAnimations}) => switch (motion) {
        MotionPref.on => true,
        MotionPref.off => false,
        MotionPref.system => platformDisablesAnimations,
      };

  AppSettings copyWith({
    AvaLanguage? language,
    ThemePref? theme,
    bool? highContrast,
    MotionPref? motion,
    double? speechRate,
  }) =>
      AppSettings(
        language: language ?? this.language,
        theme: theme ?? this.theme,
        highContrast: highContrast ?? this.highContrast,
        motion: motion ?? this.motion,
        speechRate: speechRate ?? this.speechRate,
      );
}

const speechRateSteps = <double>[0.6, 0.8, 1.0, 1.2, 1.4];

/// Persisted user preferences (SharedPreferences — nothing sensitive).
class SettingsController extends Notifier<AppSettings> {
  static const _kLang = 'ava.lang';
  static const _kTheme = 'ava.theme';
  static const _kContrast = 'ava.contrast';
  static const _kMotion = 'ava.motion';
  static const _kRate = 'ava.speechRate';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    T pick<T extends Enum>(List<T> values, String? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);
    return AppSettings(
      language: AvaLanguage.parse(p.getString(_kLang) ?? 'ar'),
      theme: pick(ThemePref.values, p.getString(_kTheme), ThemePref.system),
      highContrast: p.getBool(_kContrast) ?? false,
      motion: pick(MotionPref.values, p.getString(_kMotion), MotionPref.system),
      speechRate: (p.getDouble(_kRate) ?? 1.0).clamp(0.6, 1.4),
    );
  }

  Future<void> setLanguage(AvaLanguage v) async {
    state = state.copyWith(language: v);
    await _prefs.setString(_kLang, v.wire);
  }

  Future<void> setTheme(ThemePref v) async {
    state = state.copyWith(theme: v);
    await _prefs.setString(_kTheme, v.name);
  }

  Future<void> setHighContrast(bool v) async {
    state = state.copyWith(highContrast: v);
    await _prefs.setBool(_kContrast, v);
  }

  Future<void> setMotion(MotionPref v) async {
    state = state.copyWith(motion: v);
    await _prefs.setString(_kMotion, v.name);
  }

  Future<void> setSpeechRate(double v) async {
    state = state.copyWith(speechRate: v);
    await _prefs.setDouble(_kRate, v);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
