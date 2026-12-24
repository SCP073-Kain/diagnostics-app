import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';

/// Colored hint/notice row: the journal's `_notice` extracted into a shared
/// widget so «Устройство» guidance rows use the same surface, radius, icon
/// and paddings (no parallel implementations).
///
/// The row is an opaque tint of [color] composited over the theme surface
/// (12 % accent, blended once): text sits on a solid colour in both themes,
/// so no translucent backdrop can show through it. Quantities measured for
/// the built-in accents (warning, success, danger, `colorScheme.error`,
/// `colorScheme.primary`) on that tint:
///
/// | pair                         | light  | dark   |
/// |------------------------------|--------|--------|
/// | accent icon on the tint      | 5.0–5.7| 8.6–10.1 |
/// | accent text on the tint      | 5.0–5.7| 8.6–10.1 |
/// | `onSurface` body on the tint | ≥ 13.3 | ≥ 11.1 |
/// | `onSurfaceVariant` body      | ≥ 7.3  | ≥ 8.4  |
/// | `colorScheme.primary` on tint| ≥ 5.0  | ≥ 8.4  |
///
/// The icon and an optional accent action use [color] directly; a custom
/// accent that is too light for its own tint falls back to `onSurface`, so a
/// calling screen can pass any theme accent. Text drawn by the caller keeps
/// the theme's default (`onSurface` / `onSurfaceVariant`), never the accent.
class AppNotice extends StatelessWidget {
  const AppNotice({
    required this.color,
    required this.text,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final Color color;
  final String text;

  /// Optional inline action (e.g. «Обновить» on a critical issue notice);
  /// null keeps the quiet text-only look the journal uses.
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Accent share of the surface under the notice tint.
  static const double tintOpacity = 0.12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = Color.alphaBlend(
      color.withValues(alpha: tintOpacity),
      scheme.surface,
    );
    final accent = accentOn(color, background);
    return Card(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
        side: BorderSide(
          color: Color.alphaBlend(color.withValues(alpha: 0.28), background),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space4),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: accent,
              size: AppTokens.iconXl,
            ),
            const SizedBox(width: AppTokens.space3),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(width: AppTokens.space3),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// [color] when it reads on [background] (WCAG text contrast ≥ 4.5:1),
  /// otherwise white or the dark foreground, so the icon is never invisible.
  static Color accentOn(Color color, Color background) =>
      _contrast(color, background) >= 4.5
      ? color
      : (background.computeLuminance() > 0.5
            ? LiquidGlassTheme.lightForeground
            : LiquidGlassTheme.whiteForeground);

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }
}
