import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

void main() {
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
      LiquidGlassTheme.maxQuality(LiquidGlassMode.simplified, TargetPlatform.macOS),
      GlassQuality.standard,
    );
    expect(
      LiquidGlassTheme.maxQuality(LiquidGlassMode.off, TargetPlatform.macOS),
      GlassQuality.minimal,
    );
  });
}
