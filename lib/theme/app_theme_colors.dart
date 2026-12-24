import 'package:material_ui/material_ui.dart';

/// Semantic colour tokens that the Material [ColorScheme] does not name
/// directly: battery ring colours, estimate badges, card borders, secondary
/// and unavailable-value text, navigation pills and opaque panel surfaces.
///
/// Every widget reads these through [AppThemeColors.of], which falls back to
/// values derived from the active [ColorScheme] when a host (a widget test,
/// a nested [Theme]) does not register the extension. That keeps the tokens
/// usable everywhere while [ThemeData] remains the single source in the app.
///
/// Contrast contract (enforced by `test/theme_tokens_test.dart`):
/// * [secondaryText] and [unavailableValue] ≥ 4.5:1 on [surface],
///   [surfaceContainerLow] and [surfaceContainerHigh];
/// * [ringTrack], [ringHealth] and [ringCharge] ≥ 3:1 against [surface]
///   (graphical objects);
/// * [estimateBadgeForeground] ≥ 4.5:1 on [estimateBadgeBackground];
/// * [navActiveForeground] ≥ 4.5:1 on [navActiveBackground];
/// * [navInactiveForeground] and [navSelectedForeground] ≥ 4.5:1 on
///   [surface], [surfaceContainerLow] and [surfaceContainerHigh];
/// * [cardBorder] ≥ 1.5:1 against [surface] (an opaque hairline);
/// * [bannerNeutralForeground] ≥ 4.5:1 on [bannerNeutralBackground];
/// * [panelOpaque] is fully opaque.
@immutable
class AppThemeColors extends ThemeExtension<AppThemeColors> {
  const AppThemeColors({
    required this.secondaryText,
    required this.unavailableValue,
    required this.cardBorder,
    required this.ringTrack,
    required this.ringHealth,
    required this.ringCharge,
    required this.estimateBadgeBackground,
    required this.estimateBadgeForeground,
    required this.navActiveBackground,
    required this.navActiveForeground,
    required this.navSelectedForeground,
    required this.navInactiveForeground,
    required this.navIndicator,
    required this.panelOpaque,
    required this.bannerNeutralBackground,
    required this.bannerNeutralForeground,
    required this.infoIcon,
  });

  /// Muted labels, captions, secondary text.
  final Color secondaryText;

  /// The «—» / «Недоступно» marker: still readable, never a disabled grey.
  final Color unavailableValue;

  /// Hairline border of cards and panels.
  final Color cardBorder;

  /// Battery ring track (full circle).
  final Color ringTrack;

  /// Battery ring arc when it shows measured wear.
  final Color ringHealth;

  /// Battery ring arc when it falls back to the current charge.
  final Color ringCharge;

  /// «≈ оценка» badge background.
  final Color estimateBadgeBackground;

  /// «≈ оценка» badge foreground.
  final Color estimateBadgeForeground;

  /// Active navigation destination fill.
  final Color navActiveBackground;

  /// Content on [navActiveBackground].
  final Color navActiveForeground;

  /// Selected destination label/icon when it sits on a translucent
  /// indicator instead of the solid pill (bottom bar).
  final Color navSelectedForeground;

  /// Unselected destination label/icon.
  final Color navInactiveForeground;

  /// Translucent navigation indicator.
  final Color navIndicator;

  /// Fully opaque window/page surface used in dark mode so nothing translucent
  /// lets a backdrop bleed through (dialogs, sheets, the app shell).
  final Color panelOpaque;

  /// Neutral status banner background.
  final Color bannerNeutralBackground;

  /// Neutral status banner foreground.
  final Color bannerNeutralForeground;

  /// Leading icon of informational rows (copy, info affordances).
  final Color infoIcon;

  /// Builds the tokens for a Material [ColorScheme].
  factory AppThemeColors.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    // Opaque blends keep the ring track and borders stable over any surface.
    final track = Color.lerp(
      scheme.surfaceContainerHighest,
      scheme.onSurfaceVariant,
      dark ? 0.55 : 0.6,
    )!;
    return AppThemeColors(
      secondaryText: scheme.onSurfaceVariant,
      unavailableValue: scheme.onSurfaceVariant,
      // An opaque hairline that reads on the page surface (≥ 1.5:1 in both
      // themes) and still stays soft: translucent `outlineVariant` over the
      // surface dropped below the threshold once composited, so the blend
      // happens here, once.
      cardBorder: Color.lerp(
        scheme.outlineVariant,
        scheme.onSurfaceVariant,
        dark ? 0.14 : 0.22,
      )!,
      ringTrack: track,
      ringHealth: scheme.primary,
      ringCharge: scheme.tertiary,
      estimateBadgeBackground: scheme.primaryContainer,
      estimateBadgeForeground: scheme.onPrimaryContainer,
      navActiveBackground: scheme.primary,
      navActiveForeground: scheme.onPrimary,
      navSelectedForeground: scheme.primary,
      navInactiveForeground: scheme.onSurfaceVariant,
      navIndicator: scheme.primaryContainer,
      panelOpaque: scheme.surface,
      bannerNeutralBackground: scheme.surfaceContainerHigh,
      bannerNeutralForeground: scheme.onSurface,
      infoIcon: scheme.onSurfaceVariant,
    );
  }

  /// Tokens of the active theme, or scheme-derived fallbacks for hosts that
  /// did not register the extension.
  static AppThemeColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppThemeColors>() ??
        AppThemeColors.fromScheme(theme.colorScheme);
  }

  @override
  AppThemeColors copyWith({
    Color? secondaryText,
    Color? unavailableValue,
    Color? cardBorder,
    Color? ringTrack,
    Color? ringHealth,
    Color? ringCharge,
    Color? estimateBadgeBackground,
    Color? estimateBadgeForeground,
    Color? navActiveBackground,
    Color? navActiveForeground,
    Color? navSelectedForeground,
    Color? navInactiveForeground,
    Color? navIndicator,
    Color? panelOpaque,
    Color? bannerNeutralBackground,
    Color? bannerNeutralForeground,
    Color? infoIcon,
  }) => AppThemeColors(
    secondaryText: secondaryText ?? this.secondaryText,
    unavailableValue: unavailableValue ?? this.unavailableValue,
    cardBorder: cardBorder ?? this.cardBorder,
    ringTrack: ringTrack ?? this.ringTrack,
    ringHealth: ringHealth ?? this.ringHealth,
    ringCharge: ringCharge ?? this.ringCharge,
    estimateBadgeBackground:
        estimateBadgeBackground ?? this.estimateBadgeBackground,
    estimateBadgeForeground:
        estimateBadgeForeground ?? this.estimateBadgeForeground,
    navActiveBackground: navActiveBackground ?? this.navActiveBackground,
    navActiveForeground: navActiveForeground ?? this.navActiveForeground,
    navSelectedForeground: navSelectedForeground ?? this.navSelectedForeground,
    navInactiveForeground:
        navInactiveForeground ?? this.navInactiveForeground,
    navIndicator: navIndicator ?? this.navIndicator,
    panelOpaque: panelOpaque ?? this.panelOpaque,
    bannerNeutralBackground:
        bannerNeutralBackground ?? this.bannerNeutralBackground,
    bannerNeutralForeground:
        bannerNeutralForeground ?? this.bannerNeutralForeground,
    infoIcon: infoIcon ?? this.infoIcon,
  );

  @override
  AppThemeColors lerp(covariant AppThemeColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppThemeColors(
      secondaryText: mix(secondaryText, other.secondaryText),
      unavailableValue: mix(unavailableValue, other.unavailableValue),
      cardBorder: mix(cardBorder, other.cardBorder),
      ringTrack: mix(ringTrack, other.ringTrack),
      ringHealth: mix(ringHealth, other.ringHealth),
      ringCharge: mix(ringCharge, other.ringCharge),
      estimateBadgeBackground: mix(
        estimateBadgeBackground,
        other.estimateBadgeBackground,
      ),
      estimateBadgeForeground: mix(
        estimateBadgeForeground,
        other.estimateBadgeForeground,
      ),
      navActiveBackground: mix(navActiveBackground, other.navActiveBackground),
      navActiveForeground: mix(navActiveForeground, other.navActiveForeground),
      navSelectedForeground: mix(
        navSelectedForeground,
        other.navSelectedForeground,
      ),
      navInactiveForeground: mix(
        navInactiveForeground,
        other.navInactiveForeground,
      ),
      navIndicator: mix(navIndicator, other.navIndicator),
      panelOpaque: mix(panelOpaque, other.panelOpaque),
      bannerNeutralBackground: mix(
        bannerNeutralBackground,
        other.bannerNeutralBackground,
      ),
      bannerNeutralForeground: mix(
        bannerNeutralForeground,
        other.bannerNeutralForeground,
      ),
      infoIcon: mix(infoIcon, other.infoIcon),
    );
  }
}
