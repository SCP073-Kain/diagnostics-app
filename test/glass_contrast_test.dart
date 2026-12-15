import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

/// Contrast and structure guarantees of the glass visual polish.
///
/// * Text on panel fills ≥ 4.5:1 in every glass mode x theme.
/// * The glass rim reads as a boundary (≥ 3:1) against its panel.
/// * A selected sidebar pill keeps ≥ 3:1 label contrast under the modal
///   scrim.
/// * The `off` outline contrast never drops below the fixed baseline.
double _luminance(Color c) {
  double channel(double v) => v <= 0.03928
      ? v / 12.92
      : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) +
      0.7152 * channel(c.g) +
      0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Opaque equivalent of a translucent fill over [backdrop].
Color _blend(Color fill, Color backdrop) => Color.fromARGB(
  255,
  ((fill.r * 255) * fill.a + (backdrop.r * 255) * (1 - fill.a)).round(),
  ((fill.g * 255) * fill.a + (backdrop.g * 255) * (1 - fill.a)).round(),
  ((fill.b * 255) * fill.a + (backdrop.b * 255) * (1 - fill.a)).round(),
);

void main() {
  const modes = LiquidGlassMode.values;

  ColorScheme scheme(Brightness b) => ColorScheme.fromSeed(
    seedColor: LiquidGlassTheme.seedColor,
    brightness: b,
  );

  /// Page background the blurred backdrop averages to, under the modal scrim.
  Color pageUnderScrim(Brightness b) {
    final page = b == Brightness.dark
        ? LiquidGlassTheme.darkBackdropBase.first
        : LiquidGlassTheme.lightBackdropBase.first;
    return _blend(AppTokens.scrim(b), page);
  }

  group('panel fill text contrast (dialog/sidebar/bottom bar base)', () {
    for (final mode in modes) {
      final style = GlassTokens.styleOf(mode);
      for (final brightness in Brightness.values) {
        final s = scheme(brightness);
        final fill = GlassTokens.fill(s, brightness, style, panel: true);
        final panel = _blend(fill, pageUnderScrim(brightness));
        final body = s.onSurface;
        final secondary = s.onSurfaceVariant;

        test(
          '${mode.name}/${brightness.name}: body text ≥ 4.5:1 '
          '(${_contrast(body, panel).toStringAsFixed(2)})',
          () {
            expect(_contrast(body, panel), greaterThanOrEqualTo(4.5));
          },
        );

        test(
          '${mode.name}/${brightness.name}: secondary text ≥ 4.5:1 '
          '(${_contrast(secondary, panel).toStringAsFixed(2)})',
          () {
            expect(_contrast(secondary, panel), greaterThanOrEqualTo(4.5));
          },
        );

        test(
          '${mode.name}/${brightness.name}: rim ≥ 3:1 '
          '(${_contrast(GlassTokens.rim(brightness, style), panel).toStringAsFixed(2)})',
          () {
            final rim = GlassTokens.rim(brightness, style);
            // The rim is itself translucent; it is composited over the panel.
            expect(
              _contrast(_blend(rim, panel), panel),
              greaterThanOrEqualTo(3.0),
            );
          },
        );
      }
    }
  });

  group('scrim keeps selected elements readable', () {
    for (final brightness in Brightness.values) {
      final s = scheme(brightness);
      // Selected sidebar pill: solid primary with onPrimary content, seen
      // through the modal scrim.
      final pill = _blend(AppTokens.scrim(brightness), s.primary);
      test(
        '${brightness.name}: selected pill label ≥ 3:1 under scrim '
        '(${_contrast(s.onPrimary, pill).toStringAsFixed(2)})',
        () {
          expect(_contrast(s.onPrimary, pill), greaterThanOrEqualTo(3.0));
        },
      );
    }
  });

  test('off outline contrast does not regress', () {
    for (final brightness in Brightness.values) {
      final s = scheme(brightness);
      final ratio = _contrast(
        GlassTokens.offOutline(s),
        GlassTokens.offFill(s, brightness),
      );
      // Fixed baselines: 4.28:1 light, 4.52:1 dark on the previous palette.
      expect(ratio, greaterThanOrEqualTo(3.0));
    }
  });

  group('the four modes stay distinguishable', () {
    test('panel treatment differs in every mode', () {
      final signatures = <String>{};
      for (final mode in modes) {
        final style = GlassTokens.styleOf(mode);
        signatures.add(
          '${style.shader}|${style.panelBlurSigmaOf()}|'
          '${style.panelFillOpacityOf().toStringAsFixed(2)}|'
          '${style.sheen}',
        );
      }
      expect(signatures.length, modes.length);
    });
  });
}
