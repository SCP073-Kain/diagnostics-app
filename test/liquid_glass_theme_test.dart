import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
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

  test('every mode resolves its own row of the style table', () {
    final full = GlassTokens.styleOf(LiquidGlassMode.full);
    final simplified = GlassTokens.styleOf(LiquidGlassMode.simplified);
    final frosted = GlassTokens.styleOf(LiquidGlassMode.frosted);
    final off = GlassTokens.styleOf(LiquidGlassMode.off);

    // Full is the only shader mode and the only one with refraction.
    expect(full.shader, isTrue);
    expect(full.refraction, greaterThan(1));
    for (final style in [simplified, frosted, off]) {
      expect(style.shader, isFalse);
      expect(style.refraction, 1);
    }

    // Blur grows from simplified to frosted and disappears when off.
    expect(simplified.blurSigma, greaterThan(0));
    expect(frosted.blurSigma, greaterThan(simplified.blurSigma));
    expect(off.blurSigma, 0);

    // The fill gets denser as the blur gets stronger; off is opaque.
    expect(simplified.fillOpacity, lessThan(frosted.fillOpacity));
    expect(off.fillOpacity, 1);

    // The highlight belongs to the light modes only.
    expect(simplified.sheen, isTrue);
    expect(frosted.sheen, isFalse);
    expect(off.sheen, isFalse);
  });

  test('only the full mode asks the package for a shader surface', () {
    for (final mode in [
      LiquidGlassMode.simplified,
      LiquidGlassMode.frosted,
      LiquidGlassMode.off,
    ]) {
      expect(
        LiquidGlassTheme.maxQuality(mode, TargetPlatform.macOS),
        GlassQuality.minimal,
        reason: '$mode must not use the shader',
      );
      expect(mode.usesShader, isFalse, reason: '$mode must not use the shader');
    }
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.full, TargetPlatform.macOS),
      GlassQuality.premium,
    );
    expect(LiquidGlassMode.full.usesShader, isTrue);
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

  test('bar labels keep 4.5:1 in every mode and theme', () {
    // The bar sits on a different surface in every mode: the shader glass, the
    // two blur fills and the plain theme panel. Selected labels sit on the
    // indicator, so they are measured against it.
    const pageLight = Color(0xfff3f6ff);
    const pageDark = Color(0xff11131c);

    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: LiquidGlassTheme.seedColor,
        brightness: brightness,
      );
      final page = brightness == Brightness.dark ? pageDark : pageLight;
      for (final mode in LiquidGlassMode.values) {
        final style = GlassTokens.styleOf(mode);
        final bar = mode == LiquidGlassMode.off
            ? scheme.surfaceContainerLow
            : Color.alphaBlend(
                GlassTokens.fill(scheme, brightness, style),
                page,
              );
        final indicator = Color.alphaBlend(
          scheme.primary.withValues(alpha: 0.16),
          bar,
        );
        expect(
          contrastRatio(scheme.primary, indicator),
          greaterThanOrEqualTo(4.5),
          reason: '${brightness.name} ${mode.name}: selected label',
        );
        expect(
          contrastRatio(
            brightness == Brightness.dark
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
            bar,
          ),
          greaterThanOrEqualTo(4.5),
          reason: '${brightness.name} ${mode.name}: unselected label',
        );
      }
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
