import 'package:material_ui/material_ui.dart';

import '../../theme/design_tokens.dart';
import 'journal_empty_state.dart';

/// Toolbar card above the journal list: the section title with its overflow
/// menu, the [JournalActionBar] row and the [JournalSearchField].
///
/// Everything here is plain, non-scrolling content — the journal has a
/// single vertical scrollable (the outer `ListView.builder`), so the toolbar
/// must never introduce its own scroll view.
class JournalToolbar extends StatelessWidget {
  const JournalToolbar({
    required this.title,
    required this.moreTooltip,
    required this.onMore,
    required this.exportJsonLabel,
    required this.exportCsvLabel,
    required this.importJsonLabel,
    required this.onExportJson,
    required this.onExportCsv,
    required this.onImportJson,
    required this.searchController,
    required this.onSearchChanged,
    this.compactSearch = false,
    super.key,
  });

  final String title;
  final String moreTooltip;
  final VoidCallback onMore;
  final String exportJsonLabel;
  final String exportCsvLabel;
  final String importJsonLabel;
  final VoidCallback onExportJson;
  final VoidCallback onExportCsv;
  final VoidCallback onImportJson;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;

  /// True when the journal column is narrower than
  /// [JournalSearchField.shortHintBreakpoint]: the search field then shows
  /// the short placeholder that fits without cutting a word.
  final bool compactSearch;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space2,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Flexible keeps the title from pushing the menu button off
                // the card at a large text scale.
                Flexible(
                  child: Text(
                    title,
                    style: textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppTokens.space1),
                IconButton(
                  tooltip: moreTooltip,
                  icon: const Icon(Icons.more_vert),
                  onPressed: onMore,
                ),
              ],
            ),
            JournalActionBar(
              exportJsonLabel: exportJsonLabel,
              exportCsvLabel: exportCsvLabel,
              importJsonLabel: importJsonLabel,
              onExportJson: onExportJson,
              onExportCsv: onExportCsv,
              onImportJson: onImportJson,
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space2),
        JournalSearchField(
          controller: searchController,
          onChanged: onSearchChanged,
          compact: compactSearch,
        ),
      ],
    );
  }
}
