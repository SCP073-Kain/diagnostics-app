import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';

/// Colored hint/notice row: the journal's `_notice` extracted into a shared
/// widget so «Устройство» guidance rows use the same surface, radius, icon
/// and paddings (no parallel implementations).
class AppNotice extends StatelessWidget {
  const AppNotice({required this.color, required this.text, super.key});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Card(
    color: color.withValues(alpha: 0.12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppTokens.space4),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: color,
            size: AppTokens.iconXl,
          ),
          const SizedBox(width: AppTokens.space3),
          Expanded(child: Text(text)),
        ],
      ),
    ),
  );
}
