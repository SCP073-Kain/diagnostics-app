import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

enum LiquidGlassMode { full, simplified, off }

extension LiquidGlassModeLabel on LiquidGlassMode {
  String get label => switch (this) {
    LiquidGlassMode.full => 'Полное',
    LiquidGlassMode.simplified => 'Упрощённое',
    LiquidGlassMode.off => 'Выключено',
  };

  String get description => switch (this) {
    LiquidGlassMode.full =>
      'Максимальное качество с автоматическим снижением при нагрузке.',
    LiquidGlassMode.simplified =>
      'Лёгкое стекло для плавной работы на любом устройстве.',
    LiquidGlassMode.off => 'Обычный интерфейс без стеклянных эффектов.',
  };
}

class LiquidGlassTheme {
  const LiquidGlassTheme._();

  static const double smallRadius = 16;
  static const double mediumRadius = 20;
  static const double largeRadius = 28;
  static const double sidebarRadius = 24;
  static const double sidebarWidth = 104;
  static const double sidebarInset = 12;
  static const double sidebarContentGap = 16;
  static const Color lightForeground = Color(0xff1c1c1e);
  static const Color darkForeground = Color(0xfff5f5f7);
  static const Color lightRim = Color(0xBFFFFFFF);
  static const Color darkRim = Color(0x40FFFFFF);
  static const Color lightSurfaceTint = Color(0x38FFFFFF);
  static const Color darkSurfaceTint = Color(0x4D1C1C1E);
  static const GlassQuality scrollingContentQuality = GlassQuality.standard;
  static const Duration screenTransitionDuration = Duration(milliseconds: 280);

  static GlassQuality maxQuality(
    LiquidGlassMode mode,
    TargetPlatform platform,
  ) => switch (mode) {
    LiquidGlassMode.off => GlassQuality.minimal,
    LiquidGlassMode.simplified => GlassQuality.standard,
    LiquidGlassMode.full => switch (platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => GlassQuality.premium,
      _ => GlassQuality.standard,
    },
  };

  static LiquidGlassMode fromName(String? name) {
    for (final mode in LiquidGlassMode.values) {
      if (mode.name == name) return mode;
    }
    return LiquidGlassMode.full;
  }
}
