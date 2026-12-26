import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';

/// Shared 48 dp style of the journal action buttons (Экспорт JSON / CSV,
/// Импорт JSON). Every button uses the same height, the label stays on one
/// line (ellipsis instead of clipping) and the width is never fixed so the
/// actions can wrap onto the next run on a narrow phone.
ButtonStyle journalActionStyle(BuildContext context) =>
    OutlinedButton.styleFrom(
      minimumSize: const Size(0, AppTokens.touchTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textStyle: const TextStyle(
        fontSize: AppDimens.controlFontSize,
        fontWeight: AppDimens.controlFontWeight,
      ),
    );

/// Style of the primary action inside the empty journal state.
ButtonStyle journalPrimaryActionStyle(BuildContext context) =>
    FilledButton.styleFrom(
      minimumSize: const Size(0, AppTokens.touchTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textStyle: const TextStyle(
        fontSize: AppDimens.controlFontSize,
        fontWeight: AppDimens.controlFontWeight,
      ),
    );

/// One toolbar action: icon + single-line label. The button never clips its
/// label — an unusually long translation ellipsizes on one line and the
/// width follows the content.
class JournalActionButton extends StatelessWidget {
  const JournalActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.buttonKey,
    this.style,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// Key placed on the button itself (e.g. `journal-export-json`).
  final Key? buttonKey;

  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: buttonKey,
    style: style ?? journalActionStyle(context),
    onPressed: onPressed,
    icon: Icon(icon, size: AppTokens.iconMd),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// The row of journal actions (Экспорт JSON, Экспорт CSV, Импорт JSON) as a
/// [Wrap] so the buttons flow to the next run on narrow screens instead of
/// overflowing. On wide layouts they sit in one row.
class JournalActionBar extends StatelessWidget {
  const JournalActionBar({
    required this.exportJsonLabel,
    required this.exportCsvLabel,
    required this.importJsonLabel,
    required this.onExportJson,
    required this.onExportCsv,
    required this.onImportJson,
    super.key,
  });

  final String exportJsonLabel;
  final String exportCsvLabel;
  final String importJsonLabel;
  final VoidCallback onExportJson;
  final VoidCallback onExportCsv;
  final VoidCallback onImportJson;

  @override
  Widget build(BuildContext context) {
    final style = journalActionStyle(context);
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: [
        JournalActionButton(
          buttonKey: const ValueKey('journal-export-json'),
          style: style,
          onPressed: onExportJson,
          icon: Icons.data_object,
          label: exportJsonLabel,
        ),
        JournalActionButton(
          buttonKey: const ValueKey('journal-export-csv'),
          style: style,
          onPressed: onExportCsv,
          icon: Icons.table_view,
          label: exportCsvLabel,
        ),
        JournalActionButton(
          buttonKey: const ValueKey('journal-import-json'),
          style: style,
          onPressed: onImportJson,
          icon: Icons.upload_file,
          label: importJsonLabel,
        ),
      ],
    );
  }
}

/// Single-line search field of the journal.
///
/// * The hint is one line with an ellipsis (`hintMaxLines: 1`); on narrow
///   phones (< [shortHintBreakpoint]) a shorter hint that fits without
///   cutting a word is used instead.
/// * [scrollPadding] adds the keyboard inset to the bottom padding, so the
///   enclosing [ListView] scrolls the focused field above the keyboard.
/// * Enter submits a search (`TextInputAction.search`).
class JournalSearchField extends StatelessWidget {
  const JournalSearchField({
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.compact = false,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  /// Whether the journal column is narrower than [shortHintBreakpoint]. The
  /// screen decides this from the real column width (a [LayoutBuilder]), so
  /// the short placeholder is used whenever the full one would not fit —
  /// including a narrow window whose [MediaQuery] still reports the old size.
  final bool compact;

  /// Screens narrower than this get the short placeholder.
  static const double shortHintBreakpoint = 420;

  /// Extra room below the field when it is scrolled into view with a
  /// keyboard: the keyboard height plus breathing space.
  static const double keyboardScrollMargin = 96;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return TextField(
      key: const ValueKey('journal-search-field'),
      controller: controller,
      focusNode: focusNode,
      maxLines: 1,
      textInputAction: TextInputAction.search,
      // The scrollable scrolls the focused field into view using this
      // padding, so the keyboard never covers it.
      scrollPadding: EdgeInsets.only(bottom: keyboard + keyboardScrollMargin),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: compact
            ? l10n.journalSearchHintShort
            : l10n.journalSearchHint,
        hintMaxLines: 1,
      ),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
  }
}

/// Quiet empty state of the journal.
///
/// Two flavours:
/// * [journalIsEmpty] — the journal has no records at all: an inbox glyph in
///   a soft token-tinted disc, the title and body, then the ways out — a
///   primary «Импорт JSON» and the secondary «Перейти к приёмке».
/// * otherwise — the filters matched nothing: a search-off glyph, the
///   filtered title/body and no actions.
///
/// The action row is a [Wrap] so the buttons never overflow at 1.3× text.
class JournalEmptyState extends StatelessWidget {
  const JournalEmptyState({
    required this.journalIsEmpty,
    required this.title,
    required this.body,
    this.importLabel,
    this.onImport,
    this.intakeLabel,
    this.onGoToIntake,
    super.key,
  });

  final bool journalIsEmpty;
  final String title;
  final String body;

  /// Label of the primary import action (shown only when [journalIsEmpty]).
  final String? importLabel;
  final VoidCallback? onImport;

  /// Label of the secondary «Перейти к приёмке» action.
  final String? intakeLabel;
  final VoidCallback? onGoToIntake;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final showActions =
        journalIsEmpty &&
        importLabel != null &&
        onImport != null &&
        intakeLabel != null &&
        onGoToIntake != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Illustration: the inbox glyph in a soft token-tinted disc.
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Icon(
              journalIsEmpty ? Icons.inbox_outlined : Icons.search_off,
              size: AppTokens.space8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            body,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: tokens.secondaryText,
            ),
            textAlign: TextAlign.center,
          ),
          if (showActions) ...[
            const SizedBox(height: AppTokens.space4),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [
                FilledButton.icon(
                  key: const ValueKey('journal-empty-import'),
                  style: journalPrimaryActionStyle(context),
                  onPressed: onImport,
                  icon: const Icon(Icons.upload_file, size: AppTokens.iconMd),
                  label: Text(
                    importLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('journal-empty-intake'),
                  style: journalActionStyle(context),
                  onPressed: onGoToIntake,
                  icon: const Icon(
                    Icons.assignment_outlined,
                    size: AppTokens.iconMd,
                  ),
                  label: Text(
                    intakeLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
