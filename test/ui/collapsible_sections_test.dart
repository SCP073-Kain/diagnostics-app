import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ПРАВКИ 2–4 integration coverage: the "about device" block holds model and
/// platform in one card, the customer information block collapses and keeps
/// its data, and the two-level faults section collapses on both screens with
/// expansion state surviving scrolling.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  Widget app([Map<String, Object> extraPreferences = const {}]) {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> seedPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'diag_scroll_hint_intake_v1': true,
      'diag_scroll_hint_journal_v1': true,
      'diag_scroll_hint_stats_v1': true,
      'diag_scroll_hint_about_v1': true,
      'diag_scroll_hint_glass_v1': true,
      ...values,
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('"about device" holds model and platform in one block', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    // The block is a glass card now (deliberate deviation from the 796dbaf
    // reference, agreed in the lean-layout task).
    final deviceCard = find
        .ancestor(
          of: find.text('Об устройстве'),
          matching: find.byType(GlassSurfaceCard),
        )
        .first;
    expect(
      find.descendant(of: deviceCard, matching: find.text('Модель')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: deviceCard, matching: find.text('Платформа')),
      findsOneWidget,
    );
    // The platform moved out of the customer block: its header card no
    // longer contains the platform selector.
    final clientHeader = find.text('Информация о клиенте');
    expect(clientHeader, findsOneWidget);
    final clientCard = find
        .ancestor(of: clientHeader, matching: find.byType(Card))
        .first;
    expect(
      find.descendant(of: clientCard, matching: find.text('Платформа')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('"about device" rows follow the date-first intake order', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    final deviceCard = find
        .ancestor(
          of: find.text('Об устройстве'),
          matching: find.byType(GlassSurfaceCard),
        )
        .first;
    // Date pill, model field, platform field, complaint field: the stored
    // keyboard/Semantics order matches this visual order.
    final rows = [
      find.descendant(
        of: deviceCard,
        matching: find.byIcon(Icons.calendar_today_outlined),
      ),
      find.descendant(of: deviceCard, matching: find.text('Модель')),
      find.descendant(of: deviceCard, matching: find.text('Платформа')),
      find.descendant(
        of: deviceCard,
        matching: find.text('Жалоба клиента своими словами'),
      ),
    ];
    // The rows keep a strict top-to-bottom order. Their layout positions are
    // measured directly: an ensureVisible per row would pin every row to the
    // viewport top and erase the very order being asserted.
    final tops = <double>[];
    for (final row in rows) {
      tops.add(tester.getTopLeft(row.first).dy);
    }
    for (var index = 1; index < tops.length; index++) {
      expect(tops[index], greaterThan(tops[index - 1]), reason: 'row order');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer block is collapsed by default and keeps typed data', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    final header = find.text('Информация о клиенте');
    // The block sits below the fold on a narrow screen.
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();

    /// Height of the collapsible area: zero while the block is collapsed
    /// even though the fields stay in the tree.
    double collapseHeight() => tester
        .getSize(find.byKey(const ValueKey('client-info-collapse')))
        .height;

    // Collapsed by default: optional mark visible, no filled summary yet.
    expect(find.text('необязательно'), findsOneWidget);
    expect(collapseHeight(), 0);
    expect(find.text('заполнено'), findsNothing);

    // Expanding shows the fields; collapsing hides them again.
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(collapseHeight(), greaterThan(0));
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    // A hairline can be left by the interruptible spring's settle tolerance.
    expect(collapseHeight(), lessThan(1));

    // Typed data survives collapsing and re-expanding.
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Клиент'),
      'Иван',
    );
    await tester.pump();
    // The header summary picks the client name up immediately.
    expect(find.text('Иван'), findsWidgets);
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    // A hairline is left by the interruptible spring's settle tolerance.
    expect(collapseHeight(), lessThan(1));
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Клиент'))
          .controller!
          .text,
      'Иван',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer block opens with a summary when already filled', (
    tester,
  ) async {
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': <Object>[],
        'draft': <String, Object?>{
          'complaint': '',
          'model': '',
          'desc': '',
          'date': '2026-12-01',
          'st': <String, Object?>{},
          'confirmed': '',
          'basis': '',
          'platform': '',
          'ex': <String, String>{'client': 'Пётр'},
          'cost': '',
          'hours': '',
          'act': '',
          'ts': 1700000000000,
        },
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    // Anything already filled opens the block on entry, with the client
    // name as the header summary.
    expect(
      tester.getSize(find.byKey(const ValueKey('client-info-collapse'))).height,
      greaterThan(0),
    );
    expect(find.text('Пётр'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('statistics faults section: two levels collapsed by default', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-statistics')));
    await tester.pumpAndSettle();

    final header = find.text('Неисправности');
    expect(header, findsOneWidget);
    expect(find.text('14 групп'), findsOneWidget);
    final groupTitle = dataset.scenarios.keys.first;
    // Collapsed top level: no group headers and no rows on screen.
    expect(find.text(groupTitle).hitTestable(), findsNothing);
    expect(find.textContaining('Старт').hitTestable(), findsNothing);

    // Expanding the top level shows the groups, but not their rows.
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.text(groupTitle).hitTestable(), findsOneWidget);
    expect(find.textContaining('Старт').hitTestable(), findsNothing);

    // Expanding a group shows its hypothesis rows.
    await tester.tap(find.text(groupTitle));
    await tester.pumpAndSettle();
    expect(find.textContaining('Старт').hitTestable(), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('statistics faults expansion survives scrolling down and back', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-statistics')));
    await tester.pumpAndSettle();

    final groupTitle = dataset.scenarios.keys.first;
    await tester.tap(find.text('Неисправности'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(groupTitle));
    await tester.pumpAndSettle();
    expect(find.textContaining('Старт').hitTestable(), findsWidgets);

    // Scroll far past the faults block and back: the lazy list disposes the
    // scrolled-out section, yet the expansion must survive.
    final list = find.byType(ListView).first;
    for (var i = 0; i < 20; i++) {
      await tester.fling(list, const Offset(0, -1200), 1200);
      await tester.pumpAndSettle();
      if (find.text(groupTitle).hitTestable().evaluate().isEmpty) break;
    }
    // The group header really left the viewport along the way.
    expect(find.text(groupTitle).hitTestable(), findsNothing);
    for (var i = 0; i < 25; i++) {
      await tester.fling(list, const Offset(0, 2000), 1200);
      await tester.pumpAndSettle();
      if (find.text(groupTitle).hitTestable().evaluate().isNotEmpty) break;
    }
    expect(find.text(groupTitle).hitTestable(), findsOneWidget);
    expect(find.textContaining('Старт').hitTestable(), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('about faults section: two levels collapsed by default', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
    await tester.pumpAndSettle();

    // The faults block is the last item of the lazy list: scroll to it.
    final list = find.byType(ListView).first;
    for (
      var i = 0;
      i < 30 && find.text('Неисправности').evaluate().isEmpty;
      i++
    ) {
      await tester.fling(list, const Offset(0, -900), 900);
      await tester.pumpAndSettle();
    }
    expect(find.text('Неисправности'), findsOneWidget);
    final groupTitle = dataset.scenarios.keys.first;
    expect(find.text(groupTitle).hitTestable(), findsNothing);
    expect(find.textContaining('Старт:').hitTestable(), findsNothing);

    await tester.tap(find.text('Неисправности'));
    await tester.pumpAndSettle();
    expect(find.text(groupTitle).hitTestable(), findsOneWidget);
    expect(find.textContaining('Старт:').hitTestable(), findsNothing);

    await tester.ensureVisible(find.text(groupTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(groupTitle));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Старт:').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Старт:').hitTestable(), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('new l10n keys exist in both locales', () {
    final ru = lookupAppLocalizations(const Locale('ru'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(ru.deviceInfoTitle, 'Об устройстве');
    expect(en.deviceInfoTitle, 'About device');
    expect(ru.clientInfoTitle, 'Информация о клиенте');
    expect(en.clientInfoTitle, 'Customer information');
    expect(ru.clientInfoOptional, 'необязательно');
    expect(en.clientInfoOptional, 'optional');
    expect(ru.clientInfoFilled, 'заполнено');
    expect(en.clientInfoFilled, 'filled');
    expect(ru.faultsTitle, 'Неисправности');
    expect(en.faultsTitle, 'Faults');
    expect(ru.faultsGroupsCount(1), '1 группа');
    expect(ru.faultsGroupsCount(2), '2 группы');
    expect(ru.faultsGroupsCount(14), '14 групп');
    expect(en.faultsGroupsCount(1), '1 group');
    expect(en.faultsGroupsCount(14), '14 groups');
    expect(ru.faultsHypothesesCount(7), '7 версий');
    expect(ru.faultsHypothesesCount(1), '1 версия');
    expect(en.faultsHypothesesCount(7), '7 hypotheses');
    expect(ru.faultsSummary(3, 1), '3 оценено · 1 подтверждено');
    expect(en.faultsSummary(3, 1), '3 evaluated · 1 confirmed');
  });
}
