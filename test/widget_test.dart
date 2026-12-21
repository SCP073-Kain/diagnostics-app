import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/theme_reveal.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    // The suite asserts Russian copy, so it pins the system language the way a
    // Russian phone reports it; `AppLanguage.system` then resolves to `ru`.
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  Widget app() {
    // The launch intro would cover the UI for the fixed frame counts the
    // tests pump; these tests exercise the screens themselves.
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  testWidgets('intake and navigation render the app screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }

    expect(find.text('Об устройстве'), findsOneWidget);
    expect(find.text('2. Осмотр при клиенте'), findsOneWidget);
    expect(find.byType(GlassSidebar), findsOneWidget);
    expect(find.byType(GlassSidebarDestination), findsNWidgets(5));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(GlassContainer), findsWidgets);
    final sidebarGlass = tester.widget<GlassContainer>(
      find
          .descendant(
            of: find.byType(GlassSidebar),
            matching: find.byType(GlassContainer),
          )
          .first,
    );
    expect(sidebarGlass.useOwnLayer, isTrue);
    expect(sidebarGlass.allowElevation, isTrue);
    final appTitle = find.text('Диагностика');
    expect(
      tester.widget<Text>(appTitle).style?.color,
      LiquidGlassTheme.lightForeground,
    );
    expect(
      Theme.of(tester.element(appTitle)).textTheme.titleLarge?.fontFamily,
      LiquidGlassTheme.fontFamily,
    );
    expect(
      tester
          .widgetList<AppHeaderIconButton>(find.byType(AppHeaderIconButton))
          .every((button) => button.mode == LiquidGlassMode.full),
      isTrue,
    );

    await tester.tap(find.byIcon(Icons.dark_mode));
    // The circle reveal captures the old look on real async, puts the
    // overlay up with the circle anchored at the icon, applies the flip
    // after the overlay's first rendered frame, then animates — drive all
    // four steps explicitly.
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    // First pump renders the overlay's anchored frame and schedules the
    // flip; the second flushes the flip's rebuild (the icon swaps).
    await tester.pump();
    // Finish the reveal (the ticker is not driven by test pumps).
    ThemeRevealScope.of(tester.element(find.byIcon(Icons.light_mode)))
        ?.debugFinishNow();
    await tester.pump();
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
    expect(
      tester.widget<Text>(appTitle).style?.color,
      LiquidGlassTheme.darkForeground,
    );
    expect(find.byType(GlassContainer), findsWidgets);
    await tester.tap(find.byIcon(Icons.light_mode));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump();
    ThemeRevealScope.of(tester.element(find.byIcon(Icons.dark_mode)))
        ?.debugFinishNow();
    await tester.pump();

    final putButton = find.text('Подставить В и А в проверки');
    await tester.ensureVisible(putButton);
    await tester.pump();
    await tester.tap(putButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Сначала выберите обращение клиента.'), findsOneWidget);

    final complaintChip = find.text('Не заряжается').first;
    await tester.ensureVisible(complaintChip);
    await tester.pump();
    await tester.tap(complaintChip);
    await tester.pumpAndSettle();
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
    var answerControl = tester.widget<AppSegmentedControl>(
      find.byKey(const ValueKey('answer-Зависит от положения кабеля')),
    );
    expect(answerControl.selectedValue, 'да');
    // The selected segment is drawn by the glass segmented control; its
    // colours come from selectedTextStyle / unselectedTextStyle.
    expect(find.byType(GlassSegmentedControl), findsWidgets);

    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pump();
    answerControl = tester.widget<AppSegmentedControl>(
      find.byKey(const ValueKey('answer-Зависит от положения кабеля')),
    );
    expect(answerControl.selectedValue, 'да');
    expect(
      tester
          .widgetList<AppHeaderIconButton>(find.byType(AppHeaderIconButton))
          .every((button) => button.mode == LiquidGlassMode.full),
      isTrue,
    );
    expect(
      tester
          .widget<GlassContainer>(
            find
                .descendant(
                  of: find.byType(GlassSidebar),
                  matching: find.byType(GlassContainer),
                )
                .first,
          )
          .useOwnLayer,
      isTrue,
    );
    // The theme is back to light after the two reveal toggles above.

    final saveButton = find.text('Сохранить в журнал');
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Сохранить и подтвердить причину'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('navigation-statistics')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Точность Топ-1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('navigation-about')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    // The support section pushed the self-check card below the fold: the
    // lazy list mounts it on demand, so scroll it into view (jump — a timed
    // ensureVisible deadlocks the test clock).
    for (
      var i = 0;
      i < 40 && find.text('Самопроверка правил').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    expect(find.text('Самопроверка правил'), findsOneWidget);
  });

  testWidgets('glass mode can be changed and persists locally', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }

    // The header no longer carries the glass button: the mode picker lives
    // in the «Кастомизация» section of «О тестере».
    expect(find.byIcon(Icons.blur_on), findsNothing);
    await tester.tap(find.text('О тестере'));
    await tester.pumpAndSettle();
    // The about list is lazy and a fast fling skips past the section
    // between frames: drag in small steps and re-check after each.
    for (
      var i = 0;
      i < 40 && find.text('Кастомизация').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(
      tester.element(find.text('Кастомизация')),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Кастомизация'));
    await tester.pumpAndSettle();
    expect(find.text('Жидкое стекло'), findsOneWidget);

    await Scrollable.ensureVisible(
      tester.element(find.text('Упрощённое')),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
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
        if (find.text('Об устройстве').evaluate().isNotEmpty) break;
      }

      if (size.width >= 820) {
        final sidebar = tester.widget<GlassSidebar>(find.byType(GlassSidebar));
        expect(sidebar.mode, isNot(LiquidGlassMode.off));
        expect(sidebar.vertical, isTrue);
        final sidebarRect = tester.getRect(find.byType(GlassSidebar));
        final contentRect = tester.getRect(find.text('Об устройстве'));
        // The answer choices' indicators also render GlassContainers; the
        // assert targets the sidebar's own surface.
        final glass = tester.widget<GlassContainer>(
          find
              .descendant(
                of: find.byType(GlassSidebar),
                matching: find.byType(GlassContainer),
              )
              .first,
        );
        expect(glass.useOwnLayer, isTrue);
        expect(
          glass.quality,
          LiquidGlassTheme.maxQuality(
            LiquidGlassMode.full,
            defaultTargetPlatform,
          ),
        );
        final destinations = tester
            .widgetList<GlassButton>(
              find.descendant(
                of: find.byType(GlassSidebar),
                matching: find.byType(GlassButton),
              ),
            )
            .toList();
        expect(destinations, hasLength(5));
        expect(destinations.every((button) => button.useOwnLayer), isTrue);
        expect(
          destinations.every(
            (button) =>
                button.quality ==
                LiquidGlassTheme.maxQuality(
                  LiquidGlassMode.full,
                  defaultTargetPlatform,
                ),
          ),
          isTrue,
        );
        expect(
          destinations
              .where((button) => button.isSelected == true)
              .single
              .style,
          GlassButtonStyle.prominent,
        );
        expect(
          destinations
              .where((button) => button.isSelected == false)
              .every((button) => button.style == GlassButtonStyle.filled),
          isTrue,
        );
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
        expect(find.byType(AppCollapsingBottomBar), findsNothing);
      } else {
        expect(find.byType(AppCollapsingBottomBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);
        final bar = tester.widget<AppCollapsingBottomBar>(
          find.byType(AppCollapsingBottomBar),
        );
        expect(
          bar.quality,
          LiquidGlassTheme.maxQuality(
            LiquidGlassMode.full,
            defaultTargetPlatform,
          ),
        );
        expect(bar.mode, LiquidGlassMode.full);
        final scaffold = tester.widget<Scaffold>(
          find
              .ancestor(
                of: find.byType(AppCollapsingBottomBar),
                matching: find.byType(Scaffold),
              )
              .first,
        );
        expect(scaffold.extendBody, isTrue);
        final intakeScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('intake-screen-scroll')),
        );
        // Narrow layout: content clears the floating bottom bar (plus the
        // peek room added by ScrollAffordance), instead of the old fixed
        // 112 px inset.
        expect(
          intakeScroll.padding?.resolve(TextDirection.ltr).bottom,
          greaterThanOrEqualTo(GlassTokens.barTotalHeight),
        );
        await tester.tap(find.byIcon(Icons.dark_mode));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.light_mode), findsOneWidget);
        final darkBar = tester.widget<AppCollapsingBottomBar>(
          find.byType(AppCollapsingBottomBar),
        );
        expect(darkBar.mode, LiquidGlassMode.full);
        await tester.tap(find.byIcon(Icons.light_mode));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('off mode preserves shared mobile control geometry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'diag_liquid_glass_mode_v1': 'off',
    });
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }

    expect(find.byType(AppCollapsingBottomBar), findsOneWidget);
    // Every mode keeps the same capsule bar; only the surface differs.
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(GlassContainer), findsNothing);
    await tester.tap(find.text('Не заряжается').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppPillButton), findsWidgets);
    expect(find.byType(FilterChip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('control geometry matches in all liquid glass modes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const headerKey = ValueKey('geometry-header');
    const headerSettingsKey = ValueKey('geometry-header-settings');
    const complaintKey = ValueKey('geometry-complaint');
    const selectedComplaintKey = ValueKey('geometry-selected-complaint');
    const exportJsonKey = ValueKey('geometry-export-json');
    const exportCsvKey = ValueKey('geometry-export-csv');
    const importJsonKey = ValueKey('geometry-import-json');
    const filterKey = ValueKey('geometry-filter');
    const answerKey = ValueKey('geometry-answer');
    const sidebarKey = ValueKey('geometry-sidebar');
    const sidebarItemKey = ValueKey('geometry-sidebar-item');
    const sidebarSecondaryItemKey = ValueKey('geometry-sidebar-secondary-item');
    const bottomBarKey = ValueKey('geometry-bottom-bar');
    const keys = [
      headerKey,
      headerSettingsKey,
      complaintKey,
      selectedComplaintKey,
      exportJsonKey,
      exportCsvKey,
      importJsonKey,
      filterKey,
      answerKey,
      sidebarKey,
      sidebarItemKey,
      sidebarSecondaryItemKey,
      bottomBarKey,
    ];

    Widget harness(LiquidGlassMode mode) {
      final quality = LiquidGlassTheme.maxQuality(mode, TargetPlatform.macOS);
      return LiquidGlassWidgets.wrap(
        brightnessResolver: Theme.maybeBrightnessOf,
        theme: const GlassThemeData.ios26(),
        child: GlassAdaptiveScope(
          minQuality: GlassQuality.minimal,
          maxQuality: quality,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: LocaleController.supportedLocales,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff2563eb),
              ),
              useMaterial3: true,
            ),
            home: Scaffold(
              backgroundColor: Colors.transparent,
              body: Stack(
                children: [
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xffd8e8ff), Color(0xfff5dcf4)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 16,
                    child: AppHeaderIconButton(
                      key: headerKey,
                      icon: Icons.dark_mode,
                      label: 'Тема',
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 76,
                    child: SizedBox(
                      width: 300,
                      child: AppSegmentedControl(
                        key: filterKey,
                        options: const ['Все', 'Не проверено', 'Отмеченные'],
                        selectedIndex: 0,
                        onSelected: (_) {},
                        mode: mode,
                        quality: quality,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 76,
                    top: 16,
                    child: AppHeaderIconButton(
                      key: headerSettingsKey,
                      icon: Icons.blur_on,
                      label: 'Стекло',
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 132,
                    child: AppPillButton(
                      key: complaintKey,
                      label: 'Не заряжается',
                      leading: const Text('🔋'),
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 250,
                    top: 132,
                    child: AppPillButton(
                      key: selectedComplaintKey,
                      label: 'Не включается',
                      leading: const Text('⚡'),
                      selected: true,
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 188,
                    child: AppPillButton(
                      key: exportJsonKey,
                      label: 'Экспорт JSON',
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 244,
                    child: SizedBox(
                      width: 240,
                      child: AppSegmentedControl(
                        key: answerKey,
                        options: const ['—', 'да', 'нет'],
                        selectedIndex: 1,
                        selectedValue: 'да',
                        onSelected: (_) {},
                        mode: mode,
                        quality: quality,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 190,
                    top: 188,
                    child: AppPillButton(
                      key: exportCsvKey,
                      label: 'Экспорт CSV',
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 360,
                    top: 188,
                    child: AppPillButton(
                      key: importJsonKey,
                      label: 'Импорт JSON',
                      mode: mode,
                      quality: quality,
                      onPressed: () {},
                    ),
                  ),
                  Positioned(
                    left: 500,
                    top: 16,
                    child: GlassSidebar(
                      key: sidebarKey,
                      mode: mode,
                      quality: quality,
                      vertical: true,
                      child: SizedBox(
                        width: LiquidGlassTheme.sidebarWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GlassSidebarDestination(
                              key: sidebarItemKey,
                              icon: Icons.assignment_outlined,
                              selectedIcon: Icons.assignment,
                              label: 'Приёмка',
                              selected: true,
                              mode: mode,
                              quality: quality,
                              onPressed: () {},
                            ),
                            GlassSidebarDestination(
                              icon: Icons.history,
                              selectedIcon: Icons.history,
                              label: 'Журнал',
                              selected: false,
                              mode: mode,
                              quality: quality,
                              onPressed: () {},
                            ),
                            GlassSidebarDestination(
                              key: sidebarSecondaryItemKey,
                              icon: Icons.bar_chart,
                              selectedIcon: Icons.bar_chart,
                              label: 'Статистика',
                              selected: false,
                              mode: mode,
                              quality: quality,
                              onPressed: () {},
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: AppBottomNavigationBar(
                key: bottomBarKey,
                selectedIndex: 0,
                onSelected: (_) {},
                mode: mode,
                quality: quality,
              ),
            ),
          ),
        ),
      );
    }

    Future<Map<Key, Rect>> rectsForMode(LiquidGlassMode mode) async {
      await tester.pumpWidget(harness(mode));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      return {for (final key in keys) key: tester.getRect(find.byKey(key))};
    }

    final fullRects = await rectsForMode(LiquidGlassMode.full);
    // Reference behaviour: shader modes use the package segmented control,
    // which brings swipe-between-segments and jelly physics.
    expect(
      find.descendant(
        of: find.byKey(filterKey),
        matching: find.byType(GlassSegmentedControl),
      ),
      findsOneWidget,
    );
    for (final mode in [
      LiquidGlassMode.simplified,
      LiquidGlassMode.frosted,
      LiquidGlassMode.off,
    ]) {
      final modeRects = await rectsForMode(mode);
      for (final key in keys) {
        expect(modeRects[key], fullRects[key], reason: '$key in $mode');
      }
    }

    expect(AppDimens.controlRadius, 22);
  });

  testWidgets('press feedback compresses and respects reduced motion', (
    tester,
  ) async {
    const controlKey = ValueKey('press-feedback-control');

    Widget harness({required bool reduceMotion}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: LocaleController.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(
          body: Center(
            // The shared press primitive used by the plain glass modes.
            child: GlassSurfaceButton(
              key: controlKey,
              mode: LiquidGlassMode.off,
              quality: GlassQuality.minimal,
              onPressed: () {},
              child: const Text('Пример'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(harness(reduceMotion: false));
    final controlSize = tester.getSize(find.byKey(controlKey));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Пример')),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      AppDimens.pressedScale,
    );
    expect(tester.getSize(find.byKey(controlKey)), controlSize);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 320));
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);

    await tester.pumpWidget(harness(reduceMotion: true));
    final reducedGesture = await tester.startGesture(
      tester.getCenter(find.text('Пример')),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await reducedGesture.up();
  });

  testWidgets('collapsible panels animate size and honor reduced motion', (
    tester,
  ) async {
    var expanded = false;
    const collapseKey = ValueKey('animated-collapse');
    const panelKey = ValueKey('expandable-panel');

    Widget harness({required bool reduceMotion}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: LocaleController.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    child: const Text('toggle'),
                  ),
                  AppAnimatedCollapse(
                    key: collapseKey,
                    expanded: expanded,
                    child: const SizedBox(height: 120, width: 180),
                  ),
                  const AppExpandablePanel(
                    key: panelKey,
                    title: Text('Expandable'),
                    child: Text('Panel content'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(harness(reduceMotion: false));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(collapseKey)).height, 0);

    await tester.tap(find.text('toggle'));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 250));
    // The collapse height is driven by a standard spring; halfway through
    // it is neither collapsed nor fully expanded.
    final halfwayHeight = tester.getSize(find.byKey(collapseKey)).height;
    expect(halfwayHeight, greaterThan(0));
    expect(halfwayHeight, lessThan(120));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(collapseKey)).height,
      moreOrLessEquals(120, epsilon: 0.5),
    );

    await tester.tap(find.text('Expandable'));
    await tester.pumpAndSettle();
    expect(find.text('Panel content'), findsOneWidget);

    expanded = false;
    await tester.pumpWidget(harness(reduceMotion: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('toggle'));
    // First pump applies the retarget, the second drives the motionFast
    // crossfade to completion; the standard spring would still be far
    // from settled after this time.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(
      tester.getSize(find.byKey(collapseKey)).height,
      moreOrLessEquals(120, epsilon: 0.5),
    );
  });

  testWidgets('shared moisture check does not duplicate scroll keys', (
    tester,
  ) async {
    // The intake hint flag is pre-set so the one-time scroll nudge does not
    // shift the form while this test taps a complaint chip.
    SharedPreferences.setMockInitialValues({
      'diag_scroll_hint_intake_v1': true,
    });
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }

    // The "about device" block is taller now (platform row moved in), so the
    // complaint pills can sit below the fold.
    final floodChip = find.text('Залитие').first;
    await tester.ensureVisible(floodChip);
    await tester.pump();
    await tester.tap(floodChip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Индикатор влаги сработал'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark summary and result cards use dark-theme colors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('navigation-journal')));
    await tester.pump(const Duration(milliseconds: 300));
    final journalMetric = find.byKey(
      const ValueKey('metric-card:Всего случаев'),
    );
    final journalLabel = find.text('Всего случаев');
    final darkScheme = Theme.of(tester.element(journalLabel)).colorScheme;
    expect(
      tester.widget<Text>(journalLabel).style?.color,
      darkScheme.onSurfaceVariant,
    );
    final journalValue = find.descendant(
      of: journalMetric,
      matching: find.text('0'),
    );
    expect(
      tester.widget<Text>(journalValue).style?.color,
      darkScheme.onSurface,
    );
    expect(find.text('Подтверждено'), findsOneWidget);
    expect(find.text('Уникальных моделей'), findsOneWidget);
    expect(find.text('В работе (открыто)'), findsNothing);
    expect(find.text('Выручка, ₽ / часов'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('navigation-statistics')));
    await tester.pump(const Duration(milliseconds: 300));
    final statsMetric = find.byKey(
      const ValueKey('metric-card:Оценено случаев'),
    );
    expect(statsMetric, findsOneWidget);
    final statsValue = find.descendant(
      of: statsMetric,
      matching: find.text('0'),
    );
    expect(
      tester.widget<Text>(statsValue).style?.color,
      Theme.of(tester.element(statsValue)).colorScheme.onSurface,
    );

    await tester.tap(find.byKey(const ValueKey('navigation-intake')));
    await tester.pump(const Duration(milliseconds: 300));
    final complaintChip = find.text('Не заряжается').first;
    await tester.ensureVisible(complaintChip);
    await tester.tap(complaintChip);
    await tester.pump(const Duration(milliseconds: 300));
    final resultTitle = find.text('Результат');
    expect(
      tester.widget<Text>(resultTitle).style?.color,
      Theme.of(tester.element(resultTitle)).textTheme.titleMedium?.color,
    );
    final nextChecksTitle = find.text('Что проверить следующим для уточнения:');
    expect(nextChecksTitle, findsOneWidget);
    // The shell is a shared AppSection now, not a tinted Material card.
    final nextChecksSection = find
        .ancestor(of: nextChecksTitle, matching: find.byType(AppSection))
        .first;
    expect(nextChecksSection, findsOneWidget);
    final nextChecksChips = tester.widgetList<ActionChip>(
      find.descendant(of: nextChecksSection, matching: find.byType(ActionChip)),
    );
    final nextChecksScheme = Theme.of(tester.element(nextChecksTitle))
        .colorScheme;
    expect(nextChecksChips, isNotEmpty);
    expect(
      nextChecksChips.every(
        (chip) =>
            chip.backgroundColor == nextChecksScheme.surfaceContainerHighest &&
            (chip.label as Text).style?.color == nextChecksScheme.onSurface,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('journal and statistics build lazily with a large journal', (
    tester,
  ) async {
    final cases = List.generate(30, (index) {
      return {
        'id': 'case-$index',
        'complaint': 'Не заряжается',
        'model': 'Redmi ${index % 7 + 9}',
        'desc': 'жалоба $index',
        'date': '2026-11-${(index % 28 + 1).toString().padLeft(2, '0')}',
        'st': {'Зависит от положения кабеля': 'да'},
        'confirmed': index.isEven ? 'Разъём' : '',
        'basis': '',
        'platform': 'Android',
        'ex': <String, String>{},
        'cost': '',
        'hours': '',
        'act': '',
        'ts': 1700000000000 + index,
      };
    });
    SharedPreferences.setMockInitialValues({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': cases,
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }

    await tester.tap(find.byKey(const ValueKey('navigation-journal')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Всего случаев'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('Подтверждено'), findsOneWidget);
    expect(find.text('В работе (открыто)'), findsNothing);
    expect(find.text('Выручка, ₽ / часов'), findsNothing);
    // The list is lazy: only the cards that fit on screen are built.
    expect(tester.widgetList(find.byType(AppSection)).length, lessThan(30));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('navigation-statistics')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Оценено случаев'), findsOneWidget);
    expect(find.text('Точность Топ-1'), findsOneWidget);
    expect(tester.widgetList(find.byType(AppSection)).length, lessThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom bar swipes between tabs in every glass mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final mode in LiquidGlassMode.values) {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: LocaleController.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AppBottomNavigationBar(
                key: ValueKey('bar-${mode.name}'),
                selectedIndex: selected,
                onSelected: (index) => selected = index,
                mode: mode,
                quality: LiquidGlassTheme.maxQuality(
                  mode,
                  TargetPlatform.macOS,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // Swipe one slot to the right: the indicator follows the finger and
      // settles on the second tab.
      final rect = tester.getRect(find.byType(AppBottomNavigationBar));
      final slot = rect.width / 4;
      await tester.dragFrom(
        Offset(rect.left + slot / 2, rect.center.dy),
        Offset(slot, 0),
      );
      await tester.pump(const Duration(milliseconds: 700));

      expect(selected, 1, reason: 'swipe must work in ${mode.name}');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('journal supports clearing with undo', (tester) async {
    final cases = List.generate(3, (index) {
      return {
        'id': 'case-$index',
        'complaint': 'Не заряжается',
        'model': 'Redmi ${index + 9}',
        'desc': '',
        'date': '2026-11-0${index + 1}',
        'st': <String, Object?>{},
        'confirmed': '',
        'basis': '',
        'platform': 'Android',
        'ex': <String, String>{},
        'cost': '',
        'hours': '',
        'act': '',
        'ts': 1700000000000 + index,
      };
    });
    SharedPreferences.setMockInitialValues({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': cases,
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.tap(find.byKey(const ValueKey('navigation-journal')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('3'), findsWidgets);

    // Open the journal actions menu and clear everything.
    await tester.tap(find.byTooltip('Действия с журналом'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить журнал'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить').last);
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Журнал пока пуст'), findsOneWidget);
    expect(find.text('Отменить'), findsOneWidget);

    // Undo restores every record.
    await tester.tap(find.text('Отменить'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Журнал пока пуст'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
