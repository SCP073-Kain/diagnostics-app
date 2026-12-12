import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../l10n/app_localizations.dart';

enum LiquidGlassMode { full, simplified, frosted, off }

extension LiquidGlassModeLabel on LiquidGlassMode {
  /// Stable key used by the localization layer, not the display text.
  String get key => name;

  /// Whether the mode draws the package's shader-based glass.
  bool get usesShader =>
      this == LiquidGlassMode.full || this == LiquidGlassMode.simplified;

  /// Whether the mode blurs the backdrop at all.
  bool get usesBlur => this != LiquidGlassMode.off;
}

class LiquidGlassTheme {
  const LiquidGlassTheme._();

  static const String fontFamily = 'NotoSans';
  static const Color seedColor = Color(0xff2563eb);
  static const double smallRadius = 16;
  static const double mediumRadius = 20;
  static const double largeRadius = 28;
  static const double sidebarRadius = 26;
  static const double sidebarWidth = 104;
  static const double sidebarInset = 12;
  static const double sidebarContentGap = 16;
  static const double bottomBarScrollInset = 112;
  static const Color lightForeground = Color(0xff1c1c1e);
  static const Color lightMutedForeground = Color(0xd93c3c43);
  static const Color answerYesAccent = Color(0xff9a3412);
  static const Color answerNoAccent = Color(0xff166534);
  static const Color answerUnknownAccent = Color(0xff3c3c43);
  static const Color darkForeground = Color(0xfff5f5f7);
  static const Color darkMutedForeground = Color(0xe6ffffff);
  static const Color whiteForeground = Color(0xffffffff);
  static const Color lightRim = Color(0xBFFFFFFF);
  static const Color darkRim = Color(0x40FFFFFF);
  static const Color lightPanelShadow = Color(0x260d1b36);
  static const Color darkPanelShadow = Color(0x70000000);
  static const Color lightSurfaceTint = Color(0x38FFFFFF);
  static const Color darkSurfaceTint = Color(0x4D1C1C1E);
  static const Color lightBackdropBlue = Color(0x497c99ff);
  static const Color lightBackdropViolet = Color(0x3d9b7cf6);
  static const Color lightBackdropRose = Color(0x33f472b6);
  static const Color darkBackdropBlue = Color(0x50748dff);
  static const Color darkBackdropViolet = Color(0x3d8b5cf6);
  static const Color darkBackdropRose = Color(0x29f472b6);
  static const Color lightBackdropCyan = Color(0x2e4fc5d8);
  static const Color darkBackdropCyan = Color(0x244fc5d8);
  static const List<Color> lightBackdropBase = [
    Color(0xfff3f6ff),
    Color(0xffedf4fb),
    Color(0xfff8f9fc),
  ];
  static const List<Color> darkBackdropBase = [
    Color(0xff0d1424),
    Color(0xff121a2b),
    Color(0xff11131c),
  ];
  static const Color lightWarning = Color(0xff8a4b08);
  static const Color darkWarning = Color(0xffffc266);
  static const Color lightSuccess = Color(0xff166534);
  static const Color darkSuccess = Color(0xff86efac);
  static const GlassQuality scrollingContentQuality = GlassQuality.standard;
  static const Duration screenTransitionDuration = Duration(milliseconds: 280);

  /// Display name of a glass mode in the current interface language.
  static String modeLabel(LiquidGlassMode mode, AppLocalizations l10n) =>
      switch (mode) {
        LiquidGlassMode.full => l10n.glassModeFull,
        LiquidGlassMode.simplified => l10n.glassModeSimplified,
        LiquidGlassMode.frosted => l10n.glassModeFrosted,
        LiquidGlassMode.off => l10n.glassModeOff,
      };

  /// One-line explanation shown under the mode in the settings sheet.
  static String modeDescription(LiquidGlassMode mode, AppLocalizations l10n) =>
      switch (mode) {
        LiquidGlassMode.full => l10n.glassModeFullDesc,
        LiquidGlassMode.simplified => l10n.glassModeSimplifiedDesc,
        LiquidGlassMode.frosted => l10n.glassModeFrostedDesc,
        LiquidGlassMode.off => l10n.glassModeOffDesc,
      };

  /// Relative rendering cost, based on the profile measurements in `perf/`.
  static String modeLoad(LiquidGlassMode mode, AppLocalizations l10n) =>
      switch (mode) {
        LiquidGlassMode.full => l10n.glassLoadHigh,
        LiquidGlassMode.simplified => l10n.glassLoadMedium,
        LiquidGlassMode.frosted => l10n.glassLoadLow,
        LiquidGlassMode.off => l10n.glassLoadMinimal,
      };

  /// Human-readable name for the quality tier actually in use.
  static String qualityLabel(GlassQuality? quality, AppLocalizations l10n) =>
      switch (quality) {
        null => l10n.glassQualityPending,
        GlassQuality.premium => l10n.glassQualityFull,
        GlassQuality.standard => l10n.glassQualityStandard,
        GlassQuality.minimal => l10n.glassQualityMinimal,
      };

  static Color foreground(Brightness brightness) =>
      brightness == Brightness.dark ? darkForeground : lightForeground;

  static Color mutedForeground(Brightness brightness) =>
      brightness == Brightness.dark
      ? darkMutedForeground
      : lightMutedForeground;

  static Color warning(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarning : lightWarning;

  static Color success(Brightness brightness) =>
      brightness == Brightness.dark ? darkSuccess : lightSuccess;

  static Color answerBackground(String value, Brightness brightness) =>
      switch (value.toLowerCase()) {
        'да' => answerYesAccent,
        'нет' => answerNoAccent,
        'не проверено' ||
        'не замерено' ||
        'не замерялся' => answerUnknownAccent,
        _ =>
          brightness == Brightness.dark
              ? darkMutedForeground
              : lightMutedForeground,
      };

  static Color answerForeground(String value, Brightness brightness) {
    final normalized = value.toLowerCase();
    if (const {
      'да',
      'нет',
      'не проверено',
      'не замерено',
      'не замерялся',
    }.contains(normalized)) {
      return whiteForeground;
    }
    return foreground(brightness);
  }

  static Color foregroundOnAccent(Color accent) =>
      accent.computeLuminance() > 0.55 ? lightForeground : whiteForeground;

  static TextStyle selectedSegmentStyle(
    Brightness brightness, {
    String? value,
  }) => TextStyle(
    color: value == null
        ? foreground(brightness)
        : answerForeground(value, brightness),
    fontWeight: FontWeight.w700,
  );

  static TextStyle unselectedSegmentStyle(Brightness brightness) => TextStyle(
    color: mutedForeground(brightness),
    fontWeight: FontWeight.w600,
  );

  /// Quality tier the package widgets use for [mode].
  ///
  /// Frosted and disabled modes never ask the package for a shader surface;
  /// they render their own fill (see `GlassSurface`).
  static GlassQuality maxQuality(
    LiquidGlassMode mode,
    TargetPlatform platform,
  ) => switch (mode) {
    LiquidGlassMode.off || LiquidGlassMode.frosted => GlassQuality.minimal,
    LiquidGlassMode.simplified => GlassQuality.standard,
    LiquidGlassMode.full => switch (platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => GlassQuality.premium,
      _ => GlassQuality.standard,
    },
  };

  /// Whether the full shader glass is expected to work well on [platform].
  ///
  /// Windows and Linux fall back to frosted glass: the package renders a
  /// simplified matte surface there, and the refraction shader is not reliable.
  static bool supportsFullGlass(TargetPlatform platform) => switch (platform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  /// Mode used on first launch, before the user picks one.
  static LiquidGlassMode defaultMode(TargetPlatform platform) =>
      supportsFullGlass(platform)
      ? LiquidGlassMode.full
      : LiquidGlassMode.frosted;

  /// Reads a stored mode name.
  ///
  /// Older builds stored three values; unknown or missing values fall back to
  /// the platform default so an upgrade never resets a valid choice.
  static LiquidGlassMode fromName(
    String? name, {
    TargetPlatform platform = TargetPlatform.macOS,
  }) {
    for (final mode in LiquidGlassMode.values) {
      if (mode.name == name) return mode;
    }
    return defaultMode(platform);
  }
}
