// Generic two-level collapsible faults section, shared by the statistics
// and about screens. Fully decoupled from diagnostics.json: it receives
// plain strings and abstract group data — all texts come in as parameters,
// no l10n keys inside.

import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';
import 'app_motion.dart';

/// One fault record as plain strings.
class FaultRow {
  const FaultRow({required this.title, this.subtitle});

  final String title;
  final String? subtitle;
}

/// One collapsible group of fault rows.
class FaultGroup {
  const FaultGroup({
    required this.id,
    required this.title,
    required this.countLabel,
    required this.rows,
    this.subtitle,
    this.icon,
  });

  /// Stable identifier, used for widget keys so expansion state survives
  /// rebuilds and scrolling.
  final String id;

  final String title;

  /// Optional secondary line in the group header (e.g. a confirmed count).
  final String? subtitle;

  /// Pre-rendered count line (e.g. `'3'` or a localised `'3 записи'`).
  final String countLabel;

  final Widget? icon;
  final List<FaultRow> rows;
}

/// Collapsible "faults" block: header with title, total count and short
/// summary; inside — a list of collapsible groups. Everything is collapsed
/// by default; expanding the section shows only the (collapsed) groups.
class FaultsSection extends StatefulWidget {
  const FaultsSection({
    required this.title,
    required this.countLabel,
    required this.summary,
    required this.groups,
    this.groupContentBuilder,
    this.sectionExpanded,
    this.onSectionChanged,
    this.expandedGroups,
    this.onGroupChanged,
    super.key,
  });

  /// Header line of the whole section.
  final String title;

  /// Total number of entries (pre-rendered string).
  final String countLabel;

  /// Short summary line under the header title.
  final String summary;

  /// Groups to show inside; rendered collapsed until each is expanded.
  final List<FaultGroup> groups;

  /// Optional custom content per group; by default the group renders its
  /// own [FaultRow] list.
  final Widget Function(BuildContext context, FaultGroup group)?
  groupContentBuilder;

  /// Controlled mode for the whole section: when non-null the section shows
  /// exactly this state and keeps none of its own. Use it when the section
  /// lives in a lazy list, where a scrolled-out widget's State is disposed —
  /// hoisting the state to an ancestor keeps expansion stable.
  final bool? sectionExpanded;

  /// Called on section header taps with the requested next state.
  final ValueChanged<bool>? onSectionChanged;

  /// Controlled mode for the groups: ids of the expanded groups. Null keeps
  /// the internal state (fine when the section never scrolls out of the
  /// viewport's cache extent).
  final Set<String>? expandedGroups;

  /// Called on group header taps with the group id and requested state.
  final void Function(String id, bool expanded)? onGroupChanged;

  @override
  State<FaultsSection> createState() => _FaultsSectionState();
}

class _FaultsSectionState extends State<FaultsSection> {
  bool _sectionExpanded = false;

  /// Expansion state lives here (not in build), keyed by group id, so it
  /// survives parent rebuilds and list scrolling. Deliberately not
  /// persisted between sessions.
  final Set<String> _expandedGroups = <String>{};

  bool get _isSectionExpanded => widget.sectionExpanded ?? _sectionExpanded;

  bool _isGroupExpanded(String id) =>
      widget.expandedGroups?.contains(id) ?? _expandedGroups.contains(id);

  void _toggleSection(bool value) {
    if (widget.sectionExpanded == null) {
      setState(() => _sectionExpanded = value);
    }
    widget.onSectionChanged?.call(value);
  }

  void _toggleGroup(String id, bool value) {
    if (widget.expandedGroups == null) {
      setState(() {
        if (value) {
          _expandedGroups.add(id);
        } else {
          _expandedGroups.remove(id);
        }
      });
    }
    widget.onGroupChanged?.call(id, value);
  }

  Widget _groupContent(BuildContext context, FaultGroup group) {
    final builder = widget.groupContentBuilder;
    if (builder != null) return builder(context, group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final row in group.rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.title, style: Theme.of(context).textTheme.bodyMedium),
                if (row.subtitle != null)
                  Text(
                    row.subtitle!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppExpandablePanel(
      title: Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
      summary: Text(widget.summary),
      trailing: Text(
        widget.countLabel,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      expanded: _isSectionExpanded,
      onChanged: _toggleSection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final group in widget.groups)
            AppExpandablePanel(
              key: ValueKey('faults-group-${group.id}'),
              panelKey: ValueKey('faults-content-${group.id}'),
              leading: group.icon,
              title: Text(group.title),
              subtitle: group.subtitle == null
                  ? null
                  : Text(group.subtitle!),
              trailing: Text(
                group.countLabel,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              expanded: _isGroupExpanded(group.id),
              onChanged: (value) => _toggleGroup(group.id, value),
              child: _groupContent(context, group),
            ),
        ],
      ),
    );
  }
}
