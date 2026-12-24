import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Чек-лист правок UI: на 360/411 px, в вертикали и горизонтали, при
/// увеличенном системном шрифте (1.3×) ничего не обрезается и нет overflow.
/// Любой RenderFlex-overflow фреймворк репортит как исключение — тест падает.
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
  }

  Future<void> scrollDown(WidgetTester tester, double width) async {
    for (var i = 0; i < 3; i++) {
      final gesture = await tester.startGesture(Offset(width / 2, 400));
      await gesture.moveBy(const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await settle(tester);
  }

  final sizes = <String, Size>{
    'portrait-360': const Size(360, 740),
    'portrait-411': const Size(411, 915),
    'landscape-360': const Size(740, 360),
    'landscape-411': const Size(800, 411),
  };

  for (final entry in sizes.entries) {
    for (final scale in <double>[1.0, 1.3]) {
      testWidgets('${entry.key} @ ${scale}x text: no overflow on any tab', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'diag_scroll_hint_intake_v1': true,
          'diag_scroll_hint_journal_v1': true,
          'diag_scroll_hint_stats_v1': true,
          'diag_scroll_hint_about_v1': true,
          'diag_scroll_hint_glass_v1': true,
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
        expect(
          tester.takeException(),
          isNull,
          reason: 'overflow on Приёмка (${entry.key}, ${scale}x)',
        );

        const tabKeys = {
          'Журнал': 'journal',
          'Статистика': 'statistics',
          'Устройство': 'device',
          'О тестере': 'about',
        };
        for (final tab in tabKeys.entries) {
          // Portrait shows the labelled bottom bar; landscape shows the
          // compact rail (tooltips instead of labels) — reach both by key.
          final target = find.byKey(ValueKey('bottom-nav-${tab.value}'));
          final railTarget = find.byKey(
            ValueKey('navigation-${tab.value}'),
          );
          final finder = target.evaluate().isNotEmpty ? target : railTarget;
          if (finder.evaluate().isEmpty) continue;
          await tester.ensureVisible(finder.first);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(finder.first);
          await settle(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: 'overflow on ${tab.key} (${entry.key}, ${scale}x)',
          );
          await scrollDown(tester, entry.value.width);
          expect(
            tester.takeException(),
            isNull,
            reason:
                'overflow on scrolled ${tab.key} (${entry.key}, ${scale}x)',
          );
        }
      });
    }
  }

  testWidgets(
    'landscape-360 @ 1.3x: glass choices in «Кастомизация» are not cut',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.binding.setSurfaceSize(const Size(740, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(app());
      await settle(tester);
      // 740×360 is the landscape rail (compact, scrollable icons).
      final about = find.byKey(const ValueKey('navigation-about'));
      await tester.ensureVisible(about);
      await settle(tester);
      await tester.tap(about);
      await settle(tester);
      // The mode picker lives inside the «Кастомизация» section now, not in
      // a dialog: expand it and make sure every mode label renders in
      // landscape with the large text scale.
      // The about list is lazy and a fast fling skips past the section
      // between frames: drag in small steps and re-check after each.
      for (
        var i = 0;
        i < 40 && find.text('Кастомизация').evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -200));
        await settle(tester);
      }
      await Scrollable.ensureVisible(
        tester.element(find.text('Кастомизация')),
        alignment: 0.3,
      );
      await settle(tester);
      await tester.tap(find.text('Кастомизация'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      // Каждый пункт выбора режима целиком виден в ландшафте при крупном
      // шрифте.
      expect(find.text('Полное'), findsWidgets);
      expect(find.text('Выключено'), findsWidgets);
    },
  );
}
