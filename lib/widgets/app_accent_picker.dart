import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';
import '../theme/glass_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_motion.dart' show AppPressScale;

/// Row of round accent swatches for the «Кастомизация» → «Цвета» group.
///
/// Every palette from [AppTokens.accents] renders as a ≥48 px circle filled
/// with its seed colour. The selected swatch carries the shared selection rim
/// ([GlassTokens.selectedRimWidth]); the outer box is constant, so selecting
/// never shifts the layout. Selection state and persistence live in the app
/// state — the picker is a pure, stateless view.
class AppAccentPicker extends StatelessWidget {
  const AppAccentPicker({
    required this.selectedId,
    required this.labels,
    required this.onSelected,
    super.key,
  });

  /// Id of the selected palette ([AccentPalette.id]); the default palette id
  /// is `default`.
  final String selectedId;

  /// Display name of every palette, keyed by id (localization layer).
  final Map<String, String> labels;

  /// Called with the tapped palette id.
  final ValueChanged<String> onSelected;

  /// Outer box of one swatch: the 48 px colour circle plus the selection rim
  /// and its gap. Constant, so the row never reflows on selection.
  static const double swatchBoxSize = 56;

  /// The colour circle itself: the Material minimum touch target.
  static const double swatchSize = 48;

  /// Gap between the colour circle and the selection rim.
  static const double _rimGap = 3;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        for (final palette in AppTokens.accents)
          _Swatch(
            key: ValueKey('accent-swatch-${palette.id}'),
            palette: palette,
            label: labels[palette.id] ?? palette.id,
            selected: palette.id == selectedId,
            onSelected: () => onSelected(palette.id),
          ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.palette,
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final AccentPalette palette;
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final ringColor = LiquidGlassTheme.foreground(
      Theme.of(context).brightness,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AppPressScale(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onSelected,
          child: SizedBox(
            width: AppAccentPicker.swatchBoxSize,
            height: AppAccentPicker.swatchBoxSize,
            child: Center(
              child: Container(
                width: AppAccentPicker.swatchSize,
                height: AppAccentPicker.swatchSize,
                // The rim wraps the circle with a constant gap; unselected
                // swatches keep an invisible rim of the same box, so the row
                // geometry never changes on selection.
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? ringColor : Colors.transparent,
                    // The rim width stays constant in both states; only its
                    // colour switches, so the row geometry never changes.
                    width: GlassTokens.selectedRimWidth,
                  ),
                ),
                padding: const EdgeInsets.all(
                  AppAccentPicker._rimGap,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.seed,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
