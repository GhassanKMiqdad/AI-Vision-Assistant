import 'package:material_ui/material_ui.dart';

import 'ava_typography.dart';
import 'tokens.g.dart';

enum AvaPaletteId { obsidian, paper, obsidianContrast, paperContrast }

AvaPalette paletteFor(AvaPaletteId id) => switch (id) {
      AvaPaletteId.obsidian => AvaPalettes.obsidian,
      AvaPaletteId.paper => AvaPalettes.paper,
      AvaPaletteId.obsidianContrast => AvaPalettes.obsidianContrast,
      AvaPaletteId.paperContrast => AvaPalettes.paperContrast,
    };

/// Design-system access point: `AvaTheme.of(context)`.
@immutable
class AvaTheme extends ThemeExtension<AvaTheme> {
  const AvaTheme({
    required this.id,
    required this.palette,
    required this.text,
    required this.textAr,
    required this.textEn,
  });

  factory AvaTheme.resolve({required bool dark, required bool highContrast, required bool arabic}) {
    final id = switch ((dark, highContrast)) {
      (true, false) => AvaPaletteId.obsidian,
      (true, true) => AvaPaletteId.obsidianContrast,
      (false, false) => AvaPaletteId.paper,
      (false, true) => AvaPaletteId.paperContrast,
    };
    final p = paletteFor(id);
    final ar = AvaTextTheme.build(arabic: true, palette: p);
    final en = AvaTextTheme.build(arabic: false, palette: p);
    return AvaTheme(id: id, palette: p, text: arabic ? ar : en, textAr: ar, textEn: en);
  }

  final AvaPaletteId id;
  final AvaPalette palette;

  /// Type for the UI locale.
  final AvaTextTheme text;

  /// Type for content in a specific language (answers, OCR, questions).
  final AvaTextTheme textAr;
  final AvaTextTheme textEn;

  bool get isDark => id == AvaPaletteId.obsidian || id == AvaPaletteId.obsidianContrast;
  bool get isHighContrast => id == AvaPaletteId.obsidianContrast || id == AvaPaletteId.paperContrast;

  /// Picks the typographic set for a piece of content, by its language.
  AvaTextTheme forContent(String? language) => switch (language) {
        'ar' => textAr,
        'en' => textEn,
        _ => text,
      };

  static AvaTheme of(BuildContext context) => Theme.of(context).extension<AvaTheme>()!;

  @override
  AvaTheme copyWith({AvaPaletteId? id}) =>
      id == null ? this : AvaTheme.resolve(dark: _isDarkId(id), highContrast: _isHcId(id), arabic: text.isArabic);

  @override
  AvaTheme lerp(covariant AvaTheme? other, double t) => (other == null || t < 0.5) ? this : other;

  static bool _isDarkId(AvaPaletteId id) => id == AvaPaletteId.obsidian || id == AvaPaletteId.obsidianContrast;
  static bool _isHcId(AvaPaletteId id) => id == AvaPaletteId.obsidianContrast || id == AvaPaletteId.paperContrast;
}

/// Builds a ThemeData whose only job is to keep the few Material primitives we
/// still use (text fields, scroll physics, selection) on-brand. All visible
/// components are custom.
ThemeData buildThemeData(AvaTheme ava) {
  final p = ava.palette;
  final t = ava.text;
  final brightness = ava.isDark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.ion,
    onPrimary: p.onIon,
    secondary: p.lumen,
    onSecondary: p.canvas,
    tertiary: p.iris,
    onTertiary: p.canvas,
    error: p.danger,
    onError: p.canvas,
    surface: p.surface,
    onSurface: p.textPrimary,
    onSurfaceVariant: p.textSecondary,
    outline: p.lineStrong,
    outlineVariant: p.hairline,
    surfaceContainerLowest: p.sunken,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.raised,
    surfaceContainerHighest: p.raised,
    shadow: const Color(0x00000000),
    scrim: p.scrim,
  );

  final underline = UnderlineInputBorder(borderSide: BorderSide(color: p.hairline));
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.canvas,
    dividerColor: p.hairline,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x00000000),
    splashColor: const Color(0x00000000),
    hoverColor: p.ion.withValues(alpha: 0.06),
    focusColor: p.ion.withValues(alpha: 0.12),
    fontFamily: t.body.fontFamily,
    textTheme: TextTheme(
      displayLarge: t.displayXL,
      displayMedium: t.displayL,
      displaySmall: t.displayM,
      titleLarge: t.title,
      titleMedium: t.label,
      bodyLarge: t.bodyL,
      bodyMedium: t.body,
      bodySmall: t.small,
      labelLarge: t.label,
      labelSmall: t.micro,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.ion,
      selectionColor: p.ion.withValues(alpha: 0.28),
      selectionHandleColor: p.ion,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: false,
      contentPadding: const EdgeInsetsDirectional.only(top: AvaSpace.s3, bottom: AvaSpace.s3),
      border: underline,
      enabledBorder: underline,
      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.ion, width: 2)),
      errorBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.danger)),
      focusedErrorBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.danger, width: 2)),
      hintStyle: t.body.copyWith(color: p.textTertiary),
      errorStyle: t.small.copyWith(color: p.danger),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(2),
      thumbColor: WidgetStatePropertyAll(p.lineStrong),
      radius: const Radius.circular(AvaRadius.instrument),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.lumen, refreshBackgroundColor: p.raised),
    extensions: [ava],
  );
}
