import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mobile «Журнал» acceptance: compact equal-height metric cards, 48 dp
/// action buttons wrapped without clipping, an import action in the empty
/// state, and a search field that survives the keyboard and narrow widths.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;
  final l10n = lookupAppLocalizations(const Locale('ru'));

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  Widget app() {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  String seededCase(String model) => jsonEncode({
    'v': 7,
    'cases': [
      {
        'id': 'case-1',
        'complaint': 'Не включается',
        'model': model,
        'desc': 'Не реагирует на кнопку питания',
        'date': '2026-12-20',
        'st': <String, dynamic>{},
        'confirmed': '',
        'basis': '',
        'platform': 'ios',
        'ex': <String, String>{},
        'cost': '',
        'hours': '',
        'act': '',
        'ts': 1766000000000,
      },
    ],
    'draft': <String, dynamic>{},
    'lastExport': null,
  });

  Future<void> openJournal(WidgetTester tester) async {
    final bottom = find.byKey(const ValueKey('bottom-nav-journal'));
    if (bottom.evaluate().isNotEmpty) {
      await tester.tap(bottom);
    } else {
      final rail = find.byKey(const ValueKey('navigation-journal'));
      await tester.ensureVisible(rail);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(rail);
    }
    await settle(tester);
  }

  /// The journal is a lazy ListView: scroll until [finder] is built.
  Future<void> scrollJournalTo(
    WidgetTester tester,
    Finder finder, {
    double delta = 180,
    int maxSteps = 12,
  }) async {
    for (var step = 0; step < maxSteps; step++) {
      if (finder.evaluate().isNotEmpty) return;
      final list = find.byType(ListView);
      if (list.evaluate().isEmpty) return;
      await tester.drag(list.first, Offset(0, -delta));
      await settle(tester);
    }
  }

  final sizes = <String, Size>{
    '360x640 portrait': const Size(360, 640),
    '800x360 landscape': const Size(800, 360),
    '800x600 narrow desktop': const Size(800, 600),
    '1280x800 desktop': const Size(1280, 800),
  };

  for (final entry in sizes.entries) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('empty journal · ${entry.key} @ ${scale}x', (tester) async {
        SharedPreferences.setMockInitialValues({
          'diag_scroll_hint_journal_v1': true,
        });
        TestWidgetsFlutterBinding
                .instance
                .platformDispatcher
                .textScaleFactorTestValue =
            scale;
        addTearDown(() {
          tester.binding.setSurfaceSize(null);
          TestWidgetsFlutterBinding.instance.platformDispatcher
              .clearTextScaleFactorTestValue();
        });
        await tester.binding.setSurfaceSize(entry.value);
        await tester.pumpWidget(app());
        await settle(tester);
        await openJournal(tester);
        expect(
          tester.takeException(),
          isNull,
          reason: 'empty journal ${entry.key} @ $scale',
        );

        // Empty state: illustration, title, and the Import JSON action.
        expect(find.text(l10n.journalEmptyTitle), findsOneWidget);
        final import = find.byKey(const ValueKey('journal-empty-import'));
        expect(import, findsOneWidget);
        expect(find.text(l10n.journalImportJson), findsWidgets);
        expect(
          tester.getSize(import).height,
          greaterThanOrEqualTo(48),
          reason: 'import button is a 48 dp touch target',
        );
        final intake = find.byKey(const ValueKey('journal-empty-intake'));
        expect(intake, findsOneWidget);
        expect(tester.getSize(intake).height, greaterThanOrEqualTo(48));

        // All three metric cards share one compact height.
        final cards = [
          for (final label in [
            l10n.statsTotalCases,
            l10n.statsConfirmed,
            l10n.statsUniqueModels,
          ])
            find.byKey(ValueKey('metric-card:$label')),
        ];
        for (final card in cards) {
          expect(card, findsOneWidget);
        }
        final heights = cards.map((card) => tester.getSize(card).height).toSet();
        expect(heights, hasLength(1), reason: 'equal metric heights');
        expect(heights.single, lessThan(scale > 1.0 ? 120 : 96));

        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final entry in <String, Size>{
    '360x640 portrait': const Size(360, 640),
    '800x360 landscape': const Size(800, 360),
    '1280x800 desktop': const Size(1280, 800),
  }.entries) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('filled journal · ${entry.key} @ ${scale}x', (tester) async {
        SharedPreferences.setMockInitialValues({
          'diag_scroll_hint_journal_v1': true,
          'diag_tester_v5': seededCase('iPhone 16 Pro Max'),
        });
        TestWidgetsFlutterBinding
                .instance
                .platformDispatcher
                .textScaleFactorTestValue =
            scale;
        addTearDown(() {
          tester.binding.setSurfaceSize(null);
          TestWidgetsFlutterBinding.instance.platformDispatcher
              .clearTextScaleFactorTestValue();
        });
        await tester.binding.setSurfaceSize(entry.value);
        await tester.pumpWidget(app());
        await settle(tester);
        await openJournal(tester);
        expect(tester.takeException(), isNull);

        // The toolbar is below the fold on low landscape viewports: scroll
        // to it like a user would.
        await scrollJournalTo(
          tester,
          find.byKey(const ValueKey('journal-export-json')),
        );

        // The three toolbar actions wrap (never clip) and are ≥48 dp tall.
        for (final key in const [
          'journal-export-json',
          'journal-export-csv',
          'journal-import-json',
        ]) {
          final button = find.byKey(ValueKey(key));
          expect(button, findsOneWidget, reason: key);
          expect(
            tester.getSize(button).height,
            greaterThanOrEqualTo(48),
            reason: '$key height',
          );
        }
        // All three buttons share one height.
        final heights = <double>{
          for (final key in const [
            'journal-export-json',
            'journal-export-csv',
            'journal-import-json',
          ])
            tester.getSize(find.byKey(ValueKey(key))).height,
        };
        expect(heights, hasLength(1));

        // Search field: one line, ellipsized hint, keyboard-aware padding.
        final search = find.byKey(const ValueKey('journal-search-field'));
        await scrollJournalTo(tester, search, delta: 120);
        expect(search, findsOneWidget);
        // Bring the field into the viewport before focusing it (the lazy
        // list may have only built it in the cache extent below the fold).
        await tester.ensureVisible(search);
        await settle(tester);
        final field = tester.widget<TextField>(search);
        expect(field.maxLines, 1);
        expect(field.textInputAction, TextInputAction.search);
        expect(field.decoration?.hintMaxLines, 1);
        expect(field.scrollPadding.bottom, greaterThanOrEqualTo(96));
        if (entry.value.width < 420) {
          expect(field.decoration?.hintText, l10n.journalSearchHintShort);
        } else {
          expect(field.decoration?.hintText, l10n.journalSearchHint);
        }
        // The hint text is laid out on one line with ellipsis.
        final hintFinder = find.descendant(
          of: search,
          matching: find.text(field.decoration!.hintText!),
        );
        if (hintFinder.evaluate().isNotEmpty) {
          final hintWidget = tester.widget<Text>(hintFinder.first);
          expect(hintWidget.maxLines, 1);
          expect(hintWidget.overflow, TextOverflow.ellipsis);
        }

        // A keyboard-sized inset shrinks the viewport, never breaks layout;
        // the focused field stays above the keyboard.
        await tester.tap(search);
        await settle(tester);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(() => tester.view.resetViewInsets());
        await settle(tester);
        expect(tester.takeException(), isNull);
        final fieldRect = tester.getRect(search);
        expect(
          fieldRect.bottom,
          lessThanOrEqualTo(entry.value.height - 100 + 1),
          reason: 'search field stays above the keyboard',
        );
        tester.view.resetViewInsets();
        await settle(tester);

        // Typing filters without overflow and keeps the matching case.
        await tester.enterText(search, 'iPhone');
        await settle(tester);
        expect(tester.takeException(), isNull);
        final caseTitle = find.textContaining('iPhone 16 Pro Max');
        await scrollJournalTo(tester, caseTitle, delta: 160);
        expect(caseTitle, findsWidgets);
        expect(find.text('Нет записей'), findsNothing);
        expect(find.text(l10n.journalFilteredEmptyTitle), findsNothing);
      });
    }
  }
}
