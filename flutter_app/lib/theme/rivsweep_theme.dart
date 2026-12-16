import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Strict 5-color semantic role enum (T0.4).
enum RivSemanticTone {
  safeGreen,
  warnAmber,
  faultRed,
  infoBlue,
  neutralGrey,
}

/// Central Theme & Design Token Registry for RivSweep GCS (T0.1 - T0.7).
/// Every color, font family, size, spacing, disabled rule, and glass surface
/// is owned here. Zero hardcoded color/font literals in screens or widgets.
@immutable
class RivSweepPalette {
  final bool highBrightness;

  // Surfaces & Glass (T0.7: 55-65% opacity panel tint dark, crisp frosted outdoor light)
  final Color canvasBg;
  final Color panelSurface;
  final Color cardSurface;
  final Color raisedSurface;
  final Color modalBarrier;
  final Color rimLightEdge;
  final Color rimTopHighlight;
  final Color hairlineDivider;
  final Color scrollShadow;

  // Typography Neutrals (T0.4 & >=4.5:1 outdoor contrast)
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // Strict 5-Color Semantics (T0.4)
  final Color safeGreen;
  final Color safeGreenFill;
  final Color safeGreenText;

  final Color warnAmber;
  final Color warnAmberFill;
  final Color warnAmberText;

  final Color faultRed;
  final Color faultRedFill;
  final Color faultRedText;

  final Color infoBlue;
  final Color infoBlueFill;
  final Color infoBlueText;

  final Color neutralGrey;
  final Color neutralGreyFill;
  final Color neutralGreyText;

  // Disabled tokens (T0.5)
  final Color disabledTrack;
  final Color disabledThumb;

  // Map-specific legibility tokens (S6, H9, H10)
  final Color mapCleanedTrack;
  final Color mapRemainingTrack;
  final Color mapHalo;
  final Color offlineMapBg;
  final Color offlineMapGrid;
  final Color offlineRiverWater;
  final Color offlineRiverBank;

  const RivSweepPalette({
    required this.highBrightness,
    required this.canvasBg,
    required this.panelSurface,
    required this.cardSurface,
    required this.raisedSurface,
    required this.modalBarrier,
    required this.rimLightEdge,
    required this.rimTopHighlight,
    required this.hairlineDivider,
    required this.scrollShadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.safeGreen,
    required this.safeGreenFill,
    required this.safeGreenText,
    required this.warnAmber,
    required this.warnAmberFill,
    required this.warnAmberText,
    required this.faultRed,
    required this.faultRedFill,
    required this.faultRedText,
    required this.infoBlue,
    required this.infoBlueFill,
    required this.infoBlueText,
    required this.neutralGrey,
    required this.neutralGreyFill,
    required this.neutralGreyText,
    required this.disabledTrack,
    required this.disabledThumb,
    required this.mapCleanedTrack,
    required this.mapRemainingTrack,
    required this.mapHalo,
    required this.offlineMapBg,
    required this.offlineMapGrid,
    required this.offlineRiverWater,
    required this.offlineRiverBank,
  });

  /// Normal crystal-clear Apple Liquid Glass over satellite/river map (refraction optics).
  static const RivSweepPalette dark = RivSweepPalette(
    highBrightness: false,
    canvasBg: Color(0xFF080C12),
    panelSurface: Color(0x10070D16), // ~6% crystal clear tint so map shines through cleanly
    cardSurface: Color(0x0E0A121E), // ~5.5% clear inner glass well
    raisedSurface: Color(0x24142236), // ~14% crystal raised control
    modalBarrier: Color(0x6605080D),
    rimLightEdge: Color(0x24FFFFFF), // hairline separator only (no thick fake white/blue borders)
    rimTopHighlight: Color(0x45FFFFFF),
    hairlineDivider: Color(0x26FFFFFF),
    scrollShadow: Color(0x66000000),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFE2E8F0),
    textMuted: Color(0xFFB6C3D4), // crisp readable over crystal glass
    safeGreen: Color(0xFF30D158),
    safeGreenFill: Color(0xA614532D),
    safeGreenText: Color(0xFFECFDF5),
    warnAmber: Color(0xFFFF9F0A),
    warnAmberFill: Color(0xA6451A03),
    warnAmberText: Color(0xFFFDE68A),
    faultRed: Color(0xFFFF453A),
    faultRedFill: Color(0xBA7F1D1D),
    faultRedText: Color(0xFFFEF2F2),
    infoBlue: Color(0xFF38BDF8),
    infoBlueFill: Color(0xA60C4A6E),
    infoBlueText: Color(0xFFE0F2FE),
    neutralGrey: Color(0xFF94A3B8),
    neutralGreyFill: Color(0x701E293B),
    neutralGreyText: Color(0xFFE2E8F0),
    disabledTrack: Color(0x5264748B),
    disabledThumb: Color(0xFF64748B),
    mapCleanedTrack: Color(0xFF30D158),
    mapRemainingTrack: Color(0xFFFACC15),
    mapHalo: Color(0xCC050910),
    offlineMapBg: Color(0xFF0A121D),
    offlineMapGrid: Color(0x3D334155),
    offlineRiverWater: Color(0x380EA5E9),
    offlineRiverBank: Color(0x9938BDF8),
  );

  /// High-Brightness Outdoor Sunlight mode (T0.6, T0.7, S10).
  static const RivSweepPalette daylight = RivSweepPalette(
    highBrightness: true,
    canvasBg: Color(0xFFE9EEF5),
    panelSurface: Color(0x6AF4F7FB), // ~42% crystal sunlit glass with real optical refraction
    cardSurface: Color(0x88FFFFFF),
    raisedSurface: Color(0x9EFFFFFF),
    modalBarrier: Color(0x720F172A),
    rimLightEdge: Color(0x240F172A),
    rimTopHighlight: Color(0xCCFFFFFF),
    hairlineDivider: Color(0x240F172A),
    scrollShadow: Color(0x330F172A),
    textPrimary: Color(0xFF0B1220),
    textSecondary: Color(0xFF1E293B),
    textMuted: Color(0xFF475569), // >= 6.0:1 on #F4F7FB
    safeGreen: Color(0xFF15803D),
    safeGreenFill: Color(0xFFE6F7ED),
    safeGreenText: Color(0xFF14532D),
    warnAmber: Color(0xFFB45309),
    warnAmberFill: Color(0xFFFEF3C7),
    warnAmberText: Color(0xFF78350F),
    faultRed: Color(0xFFB91C1C),
    faultRedFill: Color(0xFFFEE2E2),
    faultRedText: Color(0xFF7F1D1D), // >= 8.0:1 on #FEE2E2 & #F4F7FB
    infoBlue: Color(0xFF0369A1),
    infoBlueFill: Color(0xFFE0F2FE),
    infoBlueText: Color(0xFF0C4A6E),
    neutralGrey: Color(0xFF475569),
    neutralGreyFill: Color(0xFFE2E8F0),
    neutralGreyText: Color(0xFF334155),
    disabledTrack: Color(0x5264748B),
    disabledThumb: Color(0xFF94A3B8),
    mapCleanedTrack: Color(0xFF15803D),
    mapRemainingTrack: Color(0xFFD97706),
    mapHalo: Color(0xE60B1220),
    offlineMapBg: Color(0xFFDDE6F0),
    offlineMapGrid: Color(0x4764748B),
    offlineRiverWater: Color(0x440284C7),
    offlineRiverBank: Color(0xAA0369A1),
  );

  // Resolves semantic accent/fill/text colors cleanly from T0.4 table.
  Color accentFor(RivSemanticTone tone) {
    switch (tone) {
      case RivSemanticTone.safeGreen:
        return safeGreen;
      case RivSemanticTone.warnAmber:
        return warnAmber;
      case RivSemanticTone.faultRed:
        return faultRed;
      case RivSemanticTone.infoBlue:
        return infoBlue;
      case RivSemanticTone.neutralGrey:
        return neutralGrey;
    }
  }

  Color fillFor(RivSemanticTone tone) {
    switch (tone) {
      case RivSemanticTone.safeGreen:
        return safeGreenFill;
      case RivSemanticTone.warnAmber:
        return warnAmberFill;
      case RivSemanticTone.faultRed:
        return faultRedFill;
      case RivSemanticTone.infoBlue:
        return infoBlueFill;
      case RivSemanticTone.neutralGrey:
        return neutralGreyFill;
    }
  }

  Color onFillTextFor(RivSemanticTone tone) {
    switch (tone) {
      case RivSemanticTone.safeGreen:
        return safeGreenText;
      case RivSemanticTone.warnAmber:
        return warnAmberText;
      case RivSemanticTone.faultRed:
        return faultRedText;
      case RivSemanticTone.infoBlue:
        return infoBlueText;
      case RivSemanticTone.neutralGrey:
        return neutralGreyText;
    }
  }

  List<Shadow>? get _uiShadows => highBrightness
      ? null
      : const [
          Shadow(color: Color(0xBB050910), blurRadius: 4, offset: Offset(0, 1)),
        ];

  // Exact Typographic Scale (T0.3 & T0.6: min 12px, body 14px, zero <12px)
  TextStyle get titleScreen => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 20.0,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get sectionLabel => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 12.0,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.72, // 0.06em (T0.3)
        color: textSecondary,
        shadows: _uiShadows,
      );

  TextStyle get body => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 14.0,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get secondary => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 13.0,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: textMuted,
        shadows: _uiShadows,
      );

  TextStyle get button => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 15.0,
        fontWeight: FontWeight.w600,
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get buttonDanger => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 15.0,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: faultRedText,
      );

  TextStyle get pill => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 13.0,
        fontWeight: FontWeight.w500,
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get headerLabel => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 12.0,
        fontWeight: FontWeight.w500,
        color: textMuted,
        shadows: _uiShadows,
      );

  TextStyle get headerValue => TextStyle(
        fontFamily: RivSweepTheme.monoFont,
        fontSize: 16.0,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get telemetryValue => TextStyle(
        fontFamily: RivSweepTheme.monoFont,
        fontSize: 16.0,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get technical => TextStyle(
        fontFamily: RivSweepTheme.monoFont,
        fontSize: 15.0,
        fontWeight: FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get version => TextStyle(
        fontFamily: RivSweepTheme.monoFont,
        fontSize: 16.0,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get logTime => TextStyle(
        fontFamily: RivSweepTheme.monoFont,
        fontSize: 13.0,
        fontWeight: FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textMuted,
        shadows: _uiShadows,
      );

  TextStyle get logMessage => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 14.0,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: textPrimary,
        shadows: _uiShadows,
      );

  TextStyle get mapLabel => TextStyle(
        fontFamily: RivSweepTheme.uiFont,
        fontSize: 12.0,
        fontWeight: FontWeight.w500,
        color: const Color(0xFFF8FAFC),
        shadows: [
          Shadow(color: mapHalo, blurRadius: 4, offset: const Offset(0, 1)),
          Shadow(color: mapHalo, blurRadius: 8, offset: Offset.zero),
        ],
      );
}

/// Static Design Tokens & BuildContext Theme Resolver (T0.1 - T0.7).
class RivSweepTheme {
  RivSweepTheme._();

  // Bundled offline fonts (T0.2)
  static const String uiFont = 'Inter';
  static const String monoFont = 'JetBrainsMono';

  // Strict 4px Spacing Scale
  static const double space4 = 4.0;
  static const double space8 = 8.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;
  static const double space32 = 32.0;

  // Touch & Minimum Accessibility Bounds (T0.6, H5, H8)
  static const double minBodyFontSize = 14.0;
  static const double minLabelFontSize = 12.0;
  static const double minTouchTarget = 48.0;

  // Disabled Rule (T0.5)
  static const double disabledOpacity = 0.45;

  // Concentric Radii (outer - padding = inner)
  static const double radiusPanel = 20.0;
  static const double radiusCard = 12.0;
  static const double radiusControl = 8.0;
  static const double radiusPill = 999.0;

  static const BorderRadius borderPanel = BorderRadius.all(Radius.circular(radiusPanel));
  static const BorderRadius borderCard = BorderRadius.all(Radius.circular(radiusCard));
  static const BorderRadius borderControl = BorderRadius.all(Radius.circular(radiusControl));
  static const BorderRadius borderPill = BorderRadius.all(Radius.circular(radiusPill));

  // Optical Glass Blur Sigmas (crystal clear center + strong refractive edge curvature)
  static const double blurPanel = 0.9;
  static const double blurOrb = 0.35;

  // Unslop single easing curve
  static const Curve easeOut = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Duration fastDuration = Duration(milliseconds: 140);
  static const Duration regularDuration = Duration(milliseconds: 220);

  /// Inherited brightness scope; defaults to Normal Dark palette if unwrapped.
  static RivSweepPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RivSweepThemeScope>();
    return scope?.palette ?? RivSweepPalette.dark;
  }

  static RivSweepPalette paletteFor({required bool highBrightness}) =>
      highBrightness ? RivSweepPalette.daylight : RivSweepPalette.dark;

  /// Composites a translucent foreground over an opaque background color
  /// (useful for verifying WCAG contrast on glass surfaces over imagery).
  static Color compositeOver(Color fg, Color bg) {
    final a = fg.a;
    final r = (fg.r * a + bg.r * (1.0 - a));
    final g = (fg.g * a + bg.g * (1.0 - a));
    final b = (fg.b * a + bg.b * (1.0 - a));
    return Color.from(alpha: 1.0, red: r, green: g, blue: b);
  }

  /// Relative WCAG 2.1 luminance [0..1].
  static double relativeLuminance(Color c) {
    double linearize(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * linearize(c.r) +
        0.7152 * linearize(c.g) +
        0.0722 * linearize(c.b);
  }

  /// WCAG contrast ratio between [foreground] and [background].
  static double contrastRatio(Color foreground, Color background) {
    final fg = foreground.a < 1.0 ? compositeOver(foreground, background) : foreground;
    final l1 = relativeLuminance(fg);
    final l2 = relativeLuminance(background);
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Builds root MaterialApp ThemeData using bundled Inter + JetBrains Mono.
  static ThemeData buildThemeData({required bool highBrightness}) {
    final p = paletteFor(highBrightness: highBrightness);
    return ThemeData(
      brightness: highBrightness ? Brightness.light : Brightness.dark,
      useMaterial3: true,
      fontFamily: uiFont,
      scaffoldBackgroundColor: p.canvasBg,
      colorScheme: highBrightness
          ? ColorScheme.light(
              primary: p.infoBlue,
              secondary: p.safeGreen,
              surface: p.cardSurface,
              error: p.faultRed,
            )
          : ColorScheme.dark(
              primary: p.infoBlue,
              secondary: p.safeGreen,
              surface: p.cardSurface,
              error: p.faultRed,
            ),
      textTheme: TextTheme(
        titleLarge: p.titleScreen,
        titleMedium: p.button,
        bodyMedium: p.body,
        bodySmall: p.secondary,
        labelLarge: p.button,
        labelMedium: p.headerLabel,
      ),
    );
  }
}

/// Propagates current [RivSweepPalette] (Normal Dark vs High-Brightness Daylight).
class RivSweepThemeScope extends InheritedWidget {
  final RivSweepPalette palette;

  const RivSweepThemeScope({
    super.key,
    required this.palette,
    required super.child,
  });

  @override
  bool updateShouldNotify(RivSweepThemeScope oldWidget) =>
      oldWidget.palette.highBrightness != palette.highBrightness;
}
