import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

/// WCAG 2.x relative luminance.
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    final scheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: brightness,
    );
    final tokens = AppThemeColors.fromScheme(scheme);
    final name = brightness.name;

    void textPair(String label, Color fg, Color bg, {double min = 4.5}) {
      test('$name: $label ≥ $min:1 (${_contrast(fg, bg).toStringAsFixed(2)})',
          () {
        expect(_contrast(fg, bg), greaterThanOrEqualTo(min), reason: label);
      });
    }

    for (final surface in <String, Color>{
      'surface': scheme.surface,
      'surfaceContainerLow': scheme.surfaceContainerLow,
      'surfaceContainerHigh': scheme.surfaceContainerHigh,
    }.entries) {
      textPair('secondaryText on ${surface.key}', tokens.secondaryText,
          surface.value);
      textPair('unavailableValue on ${surface.key}', tokens.unavailableValue,
          surface.value);
      textPair('navInactiveForeground on ${surface.key}',
          tokens.navInactiveForeground, surface.value);
      textPair('navSelectedForeground on ${surface.key}',
          tokens.navSelectedForeground, surface.value);
    }

    textPair('bannerNeutralForeground on bannerNeutralBackground',
        tokens.bannerNeutralForeground, tokens.bannerNeutralBackground);
    textPair('estimateBadgeForeground on estimateBadgeBackground',
        tokens.estimateBadgeForeground, tokens.estimateBadgeBackground);
    textPair('navActiveForeground on navActiveBackground',
        tokens.navActiveForeground, tokens.navActiveBackground);

    textPair('ringTrack on surface (graphics)', tokens.ringTrack,
        scheme.surface, min: 3);
    textPair('ringHealth on surface (graphics)', tokens.ringHealth,
        scheme.surface, min: 3);
    textPair('ringCharge on surface (graphics)', tokens.ringCharge,
        scheme.surface, min: 3);

    test('$name: cardBorder is visible against surface (≥1.5:1)', () {
      expect(_contrast(tokens.cardBorder, scheme.surface),
          greaterThanOrEqualTo(1.5));
    });

    test('$name: panelOpaque is fully opaque', () {
      expect(tokens.panelOpaque.a, 1.0);
      expect(tokens.panelOpaque, scheme.surface);
    });
  }

  testWidgets('AppThemeColors.of falls back to scheme-derived tokens', (
    tester,
  ) async {
    late AppThemeColors resolved;
    final scheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: Brightness.dark,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: scheme, useMaterial3: true),
        home: Builder(
          builder: (context) {
            resolved = AppThemeColors.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolved.navActiveBackground, scheme.primary);
    expect(resolved.navActiveForeground, scheme.onPrimary);
    expect(resolved.panelOpaque, scheme.surface);
  });

  test('copyWith and lerp keep every token finite', () {
    final light = AppThemeColors.fromScheme(
      ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: Brightness.light,
      ),
    );
    final dark = AppThemeColors.fromScheme(
      ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: Brightness.dark,
      ),
    );
    final mid = light.lerp(dark, 0.5);
    expect(mid.ringHealth.a, 1.0);
    expect(light.copyWith(secondaryText: dark.secondaryText).secondaryText,
        dark.secondaryText);
  });
}
