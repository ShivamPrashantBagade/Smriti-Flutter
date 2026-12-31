import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Every SMRITI colour: Dawn (light) and Night (dark).
class Palette {
  const Palette({required this.canvas, required this.surface, required this.surfaceSunk, required this.surfaceHigh, required this.hairline,
    required this.outline, required this.ink, required this.inkMuted, required this.inkSubtle, required this.primary, required this.onPrimary,
    required this.primaryContainer, required this.onPrimaryContainer, required this.gold, required this.goldInk, required this.goldContainer,
    required this.onGoldContainer, required this.saffron, required this.sage, required this.sageContainer, required this.clay,
    required this.error, required this.errorContainer, required this.onErrorContainer, required this.scrim, required this.dark});
  final Color canvas, surface, surfaceSunk, surfaceHigh, hairline, outline, ink, inkMuted, inkSubtle, primary, onPrimary, primaryContainer,
      onPrimaryContainer, gold, goldInk, goldContainer, onGoldContainer, saffron, sage, sageContainer, clay, error, errorContainer,
      onErrorContainer, scrim;
  final bool dark;
  static const veil = Color(0x940E1416), veilInk = Color(0xFFFFF8EC), veilMuted = Color(0xFFE9DFCF);
}

const dawn = Palette(canvas: Color(0xFFFBF7F0), surface: Color(0xFFFFFDF9), surfaceSunk: Color(0xFFF3ECE0), surfaceHigh: Color(0xFFEAE1D2),
    hairline: Color(0xFFE4DACB), outline: Color(0xFF7D857F), ink: Color(0xFF1F2624), inkMuted: Color(0xFF55605C), inkSubtle: Color(0xFF68706C),
    primary: Color(0xFF2C6A66), onPrimary: Color(0xFFFFFFFF), primaryContainer: Color(0xFFCFE8E3), onPrimaryContainer: Color(0xFF0F3B38),
    gold: Color(0xFFB8862B), goldInk: Color(0xFF7F5A12), goldContainer: Color(0xFFF6E6C4), onGoldContainer: Color(0xFF4A3305),
    saffron: Color(0xFFC9652B), sage: Color(0xFF3D6544), sageContainer: Color(0xFFDCEBDC), clay: Color(0xFF8A4E3A), error: Color(0xFFA3402F),
    errorContainer: Color(0xFFF8DDD6), onErrorContainer: Color(0xFF5C1A0F), scrim: Color(0x800E1416), dark: false);

const night = Palette(canvas: Color(0xFF111517), surface: Color(0xFF171C1E), surfaceSunk: Color(0xFF1E2427), surfaceHigh: Color(0xFF283033),
    hairline: Color(0xFF2C3437), outline: Color(0xFF6F7672), ink: Color(0xFFECE6DC), inkMuted: Color(0xFFB9B3A8), inkSubtle: Color(0xFF8F8A80),
    primary: Color(0xFF8FD0C8), onPrimary: Color(0xFF00332F), primaryContainer: Color(0xFF1F4F4B), onPrimaryContainer: Color(0xFFC9EEE8),
    gold: Color(0xFFE7C27C), goldInk: Color(0xFFE7C27C), goldContainer: Color(0xFF4A3814), onGoldContainer: Color(0xFFF6E3BC),
    saffron: Color(0xFFF0A070), sage: Color(0xFF9CCAA2), sageContainer: Color(0xFF22382A), clay: Color(0xFFE2A891), error: Color(0xFFF0A493),
    errorContainer: Color(0xFF4A221A), onErrorContainer: Color(0xFFFBD9D1), scrim: Color(0x99000000), dark: true);

class PaletteScope extends InheritedWidget {
  const PaletteScope({super.key, required this.palette, this.lang = 'en', required super.child});
  final Palette palette;

  /// The app's language: a change redraws every text.
  final String lang;
  @override
  bool updateShouldNotify(PaletteScope old) => old.palette != palette || old.lang != lang;
}

extension PaletteContext on BuildContext {
  Palette get c => dependOnInheritedWidgetOfExactType<PaletteScope>()!.palette;
}

/// A text style given as the design does: size and line height in points.
TextStyle ts(double size, double line, [FontWeight w = FontWeight.w400, double spacing = 0]) => TextStyle(
    fontFamily: 'Mukta', fontSize: size, height: line / size, fontWeight: w, letterSpacing: spacing, leadingDistribution: TextLeadingDistribution.proportional);

const w5 = FontWeight.w500, w6 = FontWeight.w600;

class Ty {
  static final displayLg = ts(40, 48, w6), headline = ts(28, 36, w6), murli = ts(19, 30, w5), titleLg = ts(20, 28, w6), titleMd = ts(17, 24, w6),
      bodyLg = ts(17, 26), body = ts(15, 22), labelLg = ts(16, 20, w6), label = ts(13, 18, w5), eyebrow = ts(12, 16, w6, 1.44);
  static final affirmation = ts(20, 30).copyWith(fontStyle: FontStyle.italic);
  static final stat = ts(36, 40).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static TextStyle head(double size, double line) => ts(size, line, w6);
  static final labelBold = ts(13, 18, w6);
}

ThemeData smritiTheme(Palette p) {
  final s = ColorScheme(brightness: p.dark ? Brightness.dark : Brightness.light, primary: p.primary, onPrimary: p.onPrimary,
      primaryContainer: p.primaryContainer, onPrimaryContainer: p.onPrimaryContainer, secondary: p.goldInk, onSecondary: p.onPrimary,
      secondaryContainer: p.goldContainer, onSecondaryContainer: p.onGoldContainer, tertiary: p.sage, onTertiary: p.onPrimary,
      tertiaryContainer: p.primaryContainer, onTertiaryContainer: p.onPrimaryContainer, error: p.error, onError: p.canvas,
      errorContainer: p.errorContainer, onErrorContainer: p.onErrorContainer, surface: p.canvas, onSurface: p.ink, onSurfaceVariant: p.inkMuted,
      surfaceContainerLowest: p.surface, surfaceContainerLow: p.surface, surfaceContainer: p.surfaceSunk, surfaceContainerHigh: p.surface,
      surfaceContainerHighest: p.surfaceHigh, outline: p.outline, outlineVariant: p.hairline, scrim: p.scrim);
  return ThemeData(useMaterial3: true, colorScheme: s, fontFamily: 'Mukta', scaffoldBackgroundColor: p.canvas,
      splashFactory: InkSparkle.splashFactory,
      dialogTheme: DialogThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          titleTextStyle: Ty.titleLg.copyWith(color: p.ink)),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface, modalBackgroundColor: p.surface, surfaceTintColor: Colors.transparent,
          modalBarrierColor: p.scrim, dragHandleColor: p.inkMuted, showDragHandle: true,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.primary, textStyle: Ty.labelLg)),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(), TargetPlatform.iOS: CupertinoPageTransitionsBuilder()}));
}
