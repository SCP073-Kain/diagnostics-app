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
    for (final answer in ['да', 'нет', 'не проверено']) {
      expect(
        contrastRatio(
          LiquidGlassTheme.answerForeground(answer, light),
          whiteIndicator,
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'Light-theme "$answer" label on the selected white segment',
      );
    }

    expect(
      contrastRatio(LiquidGlassTheme.mutedForeground(dark), darkSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(LiquidGlassTheme.foreground(dark), darkSurface),
      greaterThanOrEqualTo(4.5),
    );

    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xff2563eb),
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
}
