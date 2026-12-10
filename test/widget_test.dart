import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
  });

  Widget app() => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: DiagnosticApp(dataset: dataset),
  );

  testWidgets('intake and navigation render the app screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    expect(find.text('1. Аппарат и обращение'), findsOneWidget);
    expect(find.text('2. Осмотр при клиенте'), findsOneWidget);
    expect(find.byType(GlassSidebar), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(GlassContainer), findsOneWidget);
    final sidebarGlass = tester.widget<GlassContainer>(
      find.byType(GlassContainer),
    );
    expect(sidebarGlass.useOwnLayer, isTrue);
    expect(sidebarGlass.allowElevation, isTrue);
    final appTitle = find.text('🔧 Диагностика приёмки  v7');
    expect(
      tester.widget<Text>(appTitle).style?.color,
      LiquidGlassTheme.lightForeground,
    );
    expect(
      tester
          .widgetList<GlassIconButton>(find.byType(GlassIconButton))
          .every(
            (button) => button.iconColor == LiquidGlassTheme.lightForeground,
          ),
      isTrue,
    );

    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pump();
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
    expect(
      tester.widget<Text>(appTitle).style?.color,
      LiquidGlassTheme.darkForeground,
    );
    expect(find.byType(GlassContainer), findsOneWidget);
    await tester.tap(find.byIcon(Icons.light_mode));
    await tester.pump();

    final putButton = find.text('Подставить В и А в проверки');
    await tester.ensureVisible(putButton);
    await tester.pump();
    await tester.tap(putButton);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Сначала выберите обращение клиента.'), findsOneWidget);

    final complaintChip = find.text('Не заряжается').first;
    await tester.ensureVisible(complaintChip);
    await tester.pump();
    await tester.tap(complaintChip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('3. Проверки: Не заряжается'), findsOneWidget);
    expect(find.textContaining('Для вывода нужно минимум'), findsOneWidget);
    final positionCheck = find.byKey(
      const ValueKey('answer-Зависит от положения кабеля'),
    );
    expect(positionCheck, findsOneWidget);
    await tester.ensureVisible(positionCheck);
    await tester.tap(
      find.descendant(of: positionCheck, matching: find.text('да')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    var answerControl = tester.widget<GlassSegmentedControl>(
      find.byKey(const ValueKey('answer-Зависит от положения кабеля')),
    );
    expect(
      answerControl.selectedTextStyle?.color,
      LiquidGlassTheme.lightAnswerYes,
    );
    expect(
      answerControl.unselectedTextStyle?.color,
      LiquidGlassTheme.lightMutedForeground,
    );

    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pump();
    answerControl = tester.widget<GlassSegmentedControl>(
      find.byKey(const ValueKey('answer-Зависит от положения кабеля')),
    );
    expect(
      answerControl.selectedTextStyle?.color,
      LiquidGlassTheme.darkForeground,
    );
    expect(
      tester
          .widgetList<GlassIconButton>(find.byType(GlassIconButton))
          .every(
            (button) => button.iconColor == LiquidGlassTheme.darkForeground,
          ),
      isTrue,
    );
    expect(
      tester.widget<GlassContainer>(find.byType(GlassContainer)).useOwnLayer,
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.light_mode));
    await tester.pump();

    final saveButton = find.text('Сохранить в журнал');
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Сохранить и подтвердить причину'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pump();

    await tester.tap(find.text('Статистика'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Точность Топ-1'), findsOneWidget);

    await tester.tap(find.text('О тестере'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Самопроверка правил'), findsOneWidget);
  });

  testWidgets('glass mode can be changed and persists locally', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    await tester.tap(find.byIcon(Icons.blur_on));
    await tester.pumpAndSettle();
    expect(find.text('Жидкое стекло'), findsOneWidget);
    expect(find.byType(GlassDialog), findsOneWidget);

    await tester.tap(find.text('Упрощённое'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('diag_liquid_glass_mode_v1'), 'simplified');
  });

  testWidgets('glass sidebar adapts across narrow and wide layouts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final size in [
      const Size(320, 720),
      const Size(900, 900),
      const Size(1440, 900),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(app());
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
      }

      if (size.width >= 820) {
        final sidebar = tester.widget<GlassSidebar>(find.byType(GlassSidebar));
        expect(sidebar.enabled, isTrue);
        expect(sidebar.vertical, isTrue);
        final sidebarRect = tester.getRect(find.byType(GlassSidebar));
        final contentRect = tester.getRect(find.text('1. Аппарат и обращение'));
        final glass = tester.widget<GlassContainer>(
          find.byType(GlassContainer),
        );
        expect(glass.useOwnLayer, isTrue);
        expect(
          glass.quality,
          LiquidGlassTheme.maxQuality(
            LiquidGlassMode.full,
            defaultTargetPlatform,
          ),
        );
        expect(find.byType(NavigationRail), findsOneWidget);
        final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(rail.backgroundColor, Colors.transparent);
        expect(rail.minWidth, LiquidGlassTheme.sidebarWidth);
        final scrollRect = tester.getRect(
          find.byKey(const ValueKey('intake-screen-scroll')),
        );
        final intakeScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('intake-screen-scroll')),
        );
        expect(
          intakeScroll.padding?.resolve(TextDirection.ltr).left,
          LiquidGlassTheme.sidebarInset +
              LiquidGlassTheme.sidebarWidth +
              LiquidGlassTheme.sidebarContentGap,
        );
        expect(scrollRect.left, lessThan(sidebarRect.right));
        expect(contentRect.left, greaterThan(sidebarRect.right));
        expect(find.byType(GlassTabBar), findsNothing);
      } else {
        expect(find.byType(GlassTabBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);
        final bar = tester.widget<GlassTabBar>(find.byType(GlassTabBar));
        expect(
          bar.quality,
          LiquidGlassTheme.maxQuality(
            LiquidGlassMode.full,
            defaultTargetPlatform,
          ),
        );
        expect(bar.selectedLabelColor, LiquidGlassTheme.lightForeground);
        expect(bar.unselectedLabelColor, LiquidGlassTheme.lightMutedForeground);
        final scaffold = tester.widget<Scaffold>(
          find
              .ancestor(
                of: find.byType(GlassTabBar),
                matching: find.byType(Scaffold),
              )
              .first,
        );
        expect(scaffold.extendBody, isTrue);
        final intakeScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('intake-screen-scroll')),
        );
        expect(
          intakeScroll.padding?.resolve(TextDirection.ltr).bottom,
          LiquidGlassTheme.bottomBarScrollInset,
        );
        await tester.tap(find.byIcon(Icons.dark_mode));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.light_mode), findsOneWidget);
        final darkBar = tester.widget<GlassTabBar>(find.byType(GlassTabBar));
        expect(darkBar.selectedLabelColor, LiquidGlassTheme.darkForeground);
        expect(
          darkBar.unselectedLabelColor,
          LiquidGlassTheme.darkMutedForeground,
        );
        await tester.tap(find.byIcon(Icons.light_mode));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('off mode uses the non-glass mobile navigation', (tester) async {
    SharedPreferences.setMockInitialValues({
      'diag_liquid_glass_mode_v1': 'off',
    });
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(GlassTabBar), findsNothing);
    expect(find.byType(GlassContainer), findsNothing);
    await tester.tap(find.text('Не заряжается').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(GlassToggle), findsNothing);
    expect(find.byType(FilterChip), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared moisture check does not duplicate scroll keys', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    await tester.tap(find.text('Залитие').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Индикатор влаги сработал'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
