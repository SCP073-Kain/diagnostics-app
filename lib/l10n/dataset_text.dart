import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Translates diagnostic content that lives in the dataset.
///
/// Scenario names, hypothesis names, check labels, choice values and rule
/// texts are **data**, not interface strings: they are stored in records, used
/// as keys by the scoring engine and shipped in `assets/data/diagnostics.json`.
/// They therefore stay in their canonical Russian form everywhere (stored
/// answers, `confirmed`, `complaint`, rule conditions), and only the *display*
/// goes through this lookup.
///
/// That keeps every saved record readable after a language switch and after an
/// upgrade, and it means the English translation is a data file rather than
/// code: `assets/data/diagnostics_en.json` mirrors the Russian dataset
/// structure, and the table below pairs the two by position.
class DatasetText {
  const DatasetText._(this._table);

  /// Russian: the canonical strings are already the display strings.
  static const DatasetText russian = DatasetText._(<String, String>{});

  final Map<String, String> _table;

  static DatasetText? _english;

  /// Cached English table, or `null` before [loadEnglish] finished.
  static DatasetText? get cachedEnglish => _english;

  /// Builds (once) the canonical → English table from the mirrored dataset.
  ///
  /// A missing or broken translation file degrades to Russian instead of
  /// failing the launch: the app stays usable in either language.
  static Future<DatasetText> loadEnglish() async {
    final cached = _english;
    if (cached != null) return cached;
    try {
      final raw = await rootBundle.loadString('assets/data/diagnostics_en.json');
      final source = jsonDecode(
        await rootBundle.loadString('assets/data/diagnostics.json'),
      );
      return _english = DatasetText._(_buildTable(source, jsonDecode(raw)));
    } on Object {
      return _english = russian;
    }
  }

  /// The table for [locale], falling back to the canonical strings.
  static DatasetText forLocale(Locale locale) =>
      locale.languageCode == 'en' ? (_english ?? russian) : russian;

  bool get isEnglish => _table.isNotEmpty;

  /// Display text for a canonical dataset string.
  String call(String canonical) => _table[canonical] ?? canonical;

  /// Pairs the Russian and English datasets position by position.
  ///
  /// Only values are compared; the JSON keys (scenario names) are the canonical
  /// identifiers and never translated.
  static Map<String, String> _buildTable(Object? source, Object? english) {
    final table = <String, String>{};
    void pair(Object? a, Object? b) {
      if (a is String) {
        if (b is String && b.isNotEmpty && b != a) table[a] = b;
        return;
      }
      if (a is List && b is List) {
        final length = a.length < b.length ? a.length : b.length;
        for (var index = 0; index < length; index++) {
          pair(a[index], b[index]);
        }
        return;
      }
      if (a is Map && b is Map) {
        for (final key in a.keys) {
          pair(a[key], b[key]);
        }
      }
    }

    if (source is Map && english is Map) {
      final sourceScenarios = source['scenarios'];
      final englishScenarios = english['scenarios'];
      if (sourceScenarios is Map && englishScenarios is Map) {
        for (final name in sourceScenarios.keys) {
          final translated = englishScenarios[name];
          // The scenario key is the canonical identifier, so the display name
          // is carried in the mirrored dataset instead of the key.
          if (translated is Map && translated['name'] is String) {
            table[name as String] = translated['name'] as String;
          }
          pair(sourceScenarios[name], translated);
        }
      }
      pair(source['shared'], english['shared']);
      pair(source['emptyValues'], english['emptyValues']);
    }
    return table;
  }
}

/// Provides the [DatasetText] for the current interface language.
class DatasetTextScope extends InheritedWidget {
  const DatasetTextScope({
    required this.text,
    required super.child,
    super.key,
  });

  final DatasetText text;

  /// The scope's text, or canonical Russian when no scope is present (tests).
  static DatasetText of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DatasetTextScope>()?.text ??
      DatasetText.russian;

  /// Same value as [of] but without registering a dependency.
  ///
  /// Used from callbacks (dialogs, toasts) that run outside a build.
  static DatasetText read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DatasetTextScope>()?.text ??
      DatasetText.russian;

  @override
  bool updateShouldNotify(DatasetTextScope oldWidget) => oldWidget.text != text;
}
