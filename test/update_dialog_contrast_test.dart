import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

/// Relative luminance as defined by WCAG 2.1.
double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double contrast(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

/// The dialog surface: the overlay fill composited over the app backdrop.
Color _dialogSurface(ColorScheme scheme, Brightness brightness) {
  final fill = GlassTokens.fill(scheme, brightness, GlassTokens.frostedStyle);
  final backdrop = brightness == Brightness.dark
      ? LiquidGlassTheme.darkBackdropBase.first
      : LiquidGlassTheme.lightBackdropBase.first;
  return Color.alphaBlend(fill, backdrop);
}

void main() {
  for (final brightness in Brightness.values) {
    final scheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: brightness,
    );
    final surface = _dialogSurface(scheme, brightness);
    final name = brightness.name;

    test('$name dialog text keeps 4.5:1 on the glass surface', () {
      expect(contrast(scheme.onSurface, surface), greaterThanOrEqualTo(4.5));
      expect(
        contrast(scheme.onSurfaceVariant, surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(scheme.error, surface), greaterThanOrEqualTo(4.5));
      expect(contrast(scheme.primary, surface), greaterThanOrEqualTo(4.5));
      expect(
        contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
    });
  }
}
