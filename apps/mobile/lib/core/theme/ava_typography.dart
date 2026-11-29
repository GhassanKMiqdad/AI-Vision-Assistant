import 'dart:ui' show FontVariation;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

import 'tokens.g.dart';

/// The Aperture Atlas type system, resolved for one script.
///
/// Arabic rules (CREATIVE_DIRECTION §3.3): never letter-spaced, never
/// upper-cased, ×1.06 optical size, ×1.12 line height, Naskh 600 for display.
@immutable
class AvaTextTheme {
  const AvaTextTheme._({
    required this.isArabic,
    required this.displayXL,
    required this.displayL,
    required this.displayM,
    required this.title,
    required this.bodyL,
    required this.body,
    required this.small,
    required this.label,
    required this.micro,
    required this.data,
  });

  factory AvaTextTheme.build({required bool arabic, required AvaPalette palette}) {
    TextStyle make(AvaTypeSpec spec, {Color? color, String? familyOverride, int? weightOverride}) {
      final family = familyOverride ?? spec.family;
      final weight = weightOverride ?? spec.weight;
      final (String font, List<String> fallback) = switch ((family, arabic)) {
        ('display', false) => (AvaFonts.displayLatin, [AvaFonts.displayArabic]),
        ('display', true) => (AvaFonts.displayArabic, [AvaFonts.displayLatin]),
        ('mono', false) => (AvaFonts.monoLatin, [AvaFonts.monoArabic]),
        ('mono', true) => (AvaFonts.monoArabic, [AvaFonts.monoLatin]),
        (_, false) => (AvaFonts.textLatin, [AvaFonts.textArabic]),
        (_, true) => (AvaFonts.textArabic, [AvaFonts.textLatin]),
      };
      // Naskh display reads best at 600; Instrument Serif has a single weight.
      final effectiveWeight = family == 'display' ? (arabic ? 600 : 400) : weight;
      final size = arabic ? spec.size * AvaType.arabicSizeMultiplier : spec.size;
      final height = arabic ? spec.lineHeight * AvaType.arabicLineHeightMultiplier : spec.lineHeight;
      return TextStyle(
        fontFamily: font,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: height,
        fontWeight: _weight(effectiveWeight),
        // Variable fonts (Plex Sans, Naskh) need the axis set explicitly.
        fontVariations: [FontVariation.weight(effectiveWeight.toDouble())],
        letterSpacing: arabic ? 0 : spec.tracking * size,
        color: color ?? palette.textPrimary,
        leadingDistribution: TextLeadingDistribution.even,
      );
    }

    // Arabic micro-labels use size + weight contrast instead of tracking/caps,
    // set in Plex Sans Arabic one step larger.
    final micro = arabic
        ? make(const AvaTypeSpec(11.5, 1.3, 600, 0, 'text'), color: palette.textSecondary)
        : make(AvaType.micro, color: palette.textSecondary);

    // Technical data always uses Western digits in Plex Mono, both locales.
    final data = TextStyle(
      fontFamily: AvaFonts.monoLatin,
      fontFamilyFallback: const [AvaFonts.monoArabic],
      fontSize: 12,
      height: 1.35,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.02 * 12,
      color: palette.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
      leadingDistribution: TextLeadingDistribution.even,
    );

    return AvaTextTheme._(
      isArabic: arabic,
      displayXL: make(AvaType.displayXL),
      displayL: make(AvaType.displayL),
      displayM: make(AvaType.displayM),
      title: make(AvaType.title),
      bodyL: make(AvaType.bodyL),
      body: make(AvaType.body),
      small: make(AvaType.small, color: palette.textSecondary),
      label: make(AvaType.label),
      micro: micro,
      data: data,
    );
  }

  final bool isArabic;
  final TextStyle displayXL;
  final TextStyle displayL;
  final TextStyle displayM;
  final TextStyle title;
  final TextStyle bodyL;
  final TextStyle body;
  final TextStyle small;
  final TextStyle label;

  /// Localised micro-label. Use [microCase] on the string for Latin caps.
  final TextStyle micro;

  /// Mono technical values (dimensions, sizes, confidences, plate numbers).
  final TextStyle data;

  /// Latin micro-labels are upper-cased; Arabic never is.
  String microCase(String s) => isArabic ? s : s.toUpperCase();

  static FontWeight _weight(int w) => switch (w) {
        <= 100 => FontWeight.w100,
        <= 200 => FontWeight.w200,
        <= 300 => FontWeight.w300,
        <= 400 => FontWeight.w400,
        <= 500 => FontWeight.w500,
        <= 600 => FontWeight.w600,
        <= 700 => FontWeight.w700,
        _ => FontWeight.w800,
      };
}

extension AvaTextStyleX on TextStyle {
  /// Sets weight on both static and variable fonts.
  TextStyle weight(int w) => copyWith(
        fontWeight: AvaTextTheme._weight(w),
        fontVariations: [FontVariation.weight(w.toDouble())],
      );
}
