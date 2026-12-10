import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

void main() {
  double contrastRatio(Color foreground, Color background) {
    final visibleForeground = Color.alphaBlend(foreground, background);
    final foregroundLuminance = visibleForeground.computeLuminance();
    final backgroundLuminance = background.computeLuminance();
    final lighter = foregroundLuminance > backgroundLuminance
        ? foregroundLuminance
        : backgroundLuminance;
    final darker = foregroundLuminance > backgroundLuminance
        ? backgroundLuminance
        : foregroundLuminance;
    return (lighter + 0.05) / (darker + 0.05);
  }

  test('full glass uses premium only on iOS, Android, and macOS', () {
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.iOS),
      GlassQuality.premium,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.android),
      GlassQuality.premium,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.macOS),
      GlassQuality.premium,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.windows),
      GlassQuality.standard,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.linux),
      GlassQuality.standard,
    );
  });

  test('simplified and disabled modes select their quality tiers', () {
    expect(
      LiquidGlassTheme.maxQuality(
        LiquidGlassMode.simplified,
        TargetPlatform.macOS,
      ),
      GlassQuality.standard,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.off, TargetPlatform.macOS),
      GlassQuality.minimal,
    );
  });

  test('glass labels meet WCAG contrast in light and dark themes', () {
    const lightSurface = Color(0xfff8f9fc);
    const darkSurface = Color(0xff12131c);
    const whiteIndicator = Color(0xffffffff);
    const light = Brightness.light;
    const dark = Brightness.dark;

    expect(
      contrastRatio(LiquidGlassTheme.mutedForeground(light), lightSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(LiquidGlassTheme.mutedForeground(light), whiteIndicator),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(LiquidGlassTheme.mutedForeground(dark), darkSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(LiquidGlassTheme.foreground(dark), darkSurface),
      greaterThanOrEqualTo(4.5),
    );

    for (final brightness in Brightness.values) {
      for (final answer in ['да', 'нет', 'не проверено']) {
        expect(
          contrastRatio(
            LiquidGlassTheme.answerForeground(answer, brightness),
            LiquidGlassTheme.answerBackground(answer, brightness),
          ),
          greaterThanOrEqualTo(4.5),
          reason: '${brightness.name} "$answer" label on selected segment',
        );
      }
    }

    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: brightness,
      );
      final accent = scheme.primary;
      expect(
        contrastRatio(LiquidGlassTheme.foregroundOnAccent(accent), accent),
        greaterThanOrEqualTo(4.5),
        reason: 'Chip label against the ${brightness.name} accent fill',
      );
      expect(
        contrastRatio(
          LiquidGlassTheme.foreground(brightness),
          scheme.secondaryContainer,
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'Navigation label against the ${brightness.name} indicator',
      );
    }
  });

  test('Material text colors meet WCAG contrast on dark and light cards', () {
    final results = <String, (double, double)>{};
    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: brightness,
      );
      final surfaceTextRatio = contrastRatio(
        scheme.onSurface,
        scheme.surfaceContainerLow,
      );
      final mutedTextRatio = contrastRatio(
        scheme.onSurfaceVariant,
        scheme.surfaceContainerLow,
      );
      final secondaryTextRatio = contrastRatio(
        scheme.onSurface,
        scheme.secondaryContainer,
      );
      final secondaryContainerTextRatio = contrastRatio(
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      );
      results[brightness.name] = (surfaceTextRatio, secondaryTextRatio);
      expect(surfaceTextRatio, greaterThanOrEqualTo(4.5));
      expect(mutedTextRatio, greaterThanOrEqualTo(4.5));
      expect(secondaryTextRatio, greaterThanOrEqualTo(4.5));
      expect(secondaryContainerTextRatio, greaterThanOrEqualTo(4.5));
    }

    final light = results[Brightness.light.name]!;
    final dark = results[Brightness.dark.name]!;
    debugPrint(
      'WCAG contrast (surface / secondaryContainer): '
      'light ${light.$1.toStringAsFixed(2)} / ${light.$2.toStringAsFixed(2)}; '
      'dark ${dark.$1.toStringAsFixed(2)} / ${dark.$2.toStringAsFixed(2)}',
    );
  });
}
