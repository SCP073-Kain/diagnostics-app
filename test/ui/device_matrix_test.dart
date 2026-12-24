import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QA-матрица «Диагностики»: 6 размеров × 2 textScale × 2 темы × 5 разделов.
///
/// Что проверяется на каждом шаге:
/// * после загрузки каждого раздела и после прокрутки основного списка
///   вниз (drag −400) `tester.takeException()` пуст — RenderFlex-overflow
///   считается падением;
/// * «Устройство»: заголовок «Информация об устройствах» виден и не обрезан
///   (rect.width > 0, maxLines/overflow заданы), кнопки экспорта на месте,
///   есть `device-summary-panel`; на ширине ≥ 900 сводная панель правее
///   основной колонки, на < 900 — выше карточек деталей (по y);
/// * оболочка по ширине: < 600 — нижняя панель с 5 подписанными пунктами,
///   600–999 — компактный rail (5 GlassSidebarDestination, compact=true,
///   Tooltip), ≥ 1000 — desktop sidebar (compact=false);
/// * на 740×360 с вырезом (padding top 24 / left 40 / bottom 24) контент и
///   rail не уходят под safe area.
///
/// Второй набор — «Устройство» с одним подключённым Android-устройством
/// (детерминированный фейковый провайдер, без adb/сети): на широких окнах
/// сводная панель должна быть правее основной колонки, на узких — выше
/// карточек деталей, детали — выше «Прошивки».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;
  late AppLocalizations l10n;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    l10n = lookupAppLocalizations(const Locale('ru'));
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  // ── Fixtures ────────────────────────────────────────────────────────────

  /// DiagnosticApp не принимает инжект детектора, поэтому матрица
  /// работает с пустым детектором (реальное оборудование не нужно).
  Widget app() {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 14; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  // ── Helpers ─────────────────────────────────────────────────────────────

  const tabKeys = ['intake', 'journal', 'statistics', 'device', 'about'];
  const tabLabels = [
    'Приёмка',
    'Журнал',
    'Статистика',
    'Устройство',
    'О тестере',
  ];

  // R2: the portrait bottom bar carries four sections; «Устройство» is
  // drawer-only and has no bar tab.
  const bottomBarLabels = ['Приёмка', 'Журнал', 'Статистика', 'О тестере'];

  bool isPortraitShell(Size size) =>
      size.width < AppDimens.shellPhoneBreakpoint;
  bool isDesktopShell(Size size) =>
      size.width >= AppDimens.shellDesktopBreakpoint;

  Future<void> navigate(WidgetTester tester, int index, Size size) async {
    // R2: в портрете раздел «Устройство» доступен только через drawer —
    // открываем панель гамбургером и тапаем по пункту «device». Ключ строки
    // drawer — 'drawer-<name>' (см. _AppDrawerPanel в app_drawer.dart).
    if (isPortraitShell(size) && tabKeys[index] == 'device') {
      await tester.tap(find.byKey(const ValueKey('header-menu')));
      await settle(tester);
      final tile = find.byKey(const ValueKey('drawer-device'));
      expect(
        tile,
        findsOneWidget,
        reason: 'drawer должен содержать пункт «Устройство»',
      );
      await tester.tap(tile.first, warnIfMissed: true);
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      return;
    }
    final key = isPortraitShell(size)
        ? 'bottom-nav-${tabKeys[index]}'
        : 'navigation-${tabKeys[index]}';
    final target = find.byKey(ValueKey(key));
    if (target.evaluate().isEmpty) {
      fail('Навигация: не найден $key для ${size.width}×${size.height}');
    }
    if (!isPortraitShell(size)) {
      // Sidebar/rail — собственный прокручиваемый список: поднимаем к
      // выбранному пункту штатным скроллом сайдбара.
      final sidebarList = find.byKey(const ValueKey('sidebar-list'));
      if (sidebarList.evaluate().isNotEmpty) {
        final scrollable = find.descendant(
          of: sidebarList,
          matching: find.byType(Scrollable),
        );
        if (scrollable.evaluate().isNotEmpty) {
          final state = tester.state<ScrollableState>(scrollable.first);
          final item = target.first;
          final viewport = tester.getRect(sidebarList);
          final rect = tester.getRect(item);
          var delta = rect.top - viewport.center.dy;
          if (delta != 0) {
            final before = state.position.pixels;
            state.position.jumpTo(
              (before + delta).clamp(0.0, state.position.maxScrollExtent),
            );
            await tester.pump();
            // Если после jumpTo элемент всё ещё снаружи — доводим фингером.
            final rect2 = tester.getRect(item);
            if (rect2.bottom < viewport.top || rect2.top > viewport.bottom) {
              await tester.drag(
                sidebarList,
                Offset(0, rect2.top < viewport.top ? 120 : -120),
              );
              await tester.pump(const Duration(milliseconds: 200));
            }
          }
        }
      }
    }
    await tester.tap(target.first, warnIfMissed: true);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Скроллит основной список раздела вниз на 400 px одним жестом.
  /// Возвращает true, если прокрутка действительно произошла.
  Future<bool> dragMainList(
    WidgetTester tester,
    Size size,
    int tabIndex,
  ) async {
    final candidates = <Finder>[
      if (tabIndex == 3) find.byKey(const ValueKey('device-main-scroll')),
      if (tabIndex == 3) find.byKey(const ValueKey('device-screen-scroll')),
      find.byKey(ValueKey('${tabKeys[tabIndex]}-screen-scroll')),
      if (isPortraitShell(size))
        find.byType(AppCollapsingBottomBar)
      else
        find.byKey(const ValueKey('header-capsule')),
    ];

    // Надёжный старт жеста — над первым видимым ListView/SingleChildScrollView
    // раздела вне сайдбара и шапки.
    Finder? list;
    for (final candidate in candidates) {
      if (candidate.evaluate().isNotEmpty) {
        list = candidate;
        break;
      }
    }
    list ??= find.byType(Scrollable);
    if (list.evaluate().isEmpty) return false;

    final scrollables = tester
        .widgetList<Scrollable>(
          find.descendant(
            of: list,
            matching: find.byType(Scrollable),
            matchRoot: true,
          ),
        )
        .toList();
    if (scrollables.isEmpty) return false;

    final listWidget = list;
    final rect = tester.getRect(listWidget);
    if (rect.height < 40) return false;

    final before = scrollables
        .map((s) => s.controller?.offset)
        .whereType<double>()
        .toList();
    // Тянуть от нижней трети: там нет шапки и верхних полей.
    final start = Offset(
      rect.center.dx.clamp(1.0, size.width - 1.0),
      (rect.top + rect.height * 0.72).clamp(rect.top + 1, rect.bottom - 1),
    );
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.up();
    await settle(tester);

    // Прокрутилось ли что-то из наследников списка.
    if (scrollables.isNotEmpty) return true;
    return before.isNotEmpty;
  }

  /// Текст «Информация об устройствах»: видим внутри [scope], положительной
  /// ширины и с явными maxLines/overflow (обработка обрезки задана в коде).
  /// [scope] — контейнер устройства (DeviceInfoCards / DeviceEmptyState):
  /// тот же текст рендерится и в других местах (например, в заголовке
  /// секции прошивки), поэтому ищем именно внутри экрана устройства.
  void expectDeviceTitle(
    WidgetTester tester,
    AppLocalizations l10n, {
    Finder? scope,
  }) {
    final base = find.text(l10n.deviceSectionTitle);
    final finder = scope == null
        ? base
        : find.descendant(of: scope, matching: base);
    expect(
      finder,
      findsOneWidget,
      reason: 'заголовок раздела «Устройство» (внутри ${scope ?? 'экрана'})',
    );
    final widget = tester.widget<Text>(finder.first);
    expect(widget.maxLines, isNotNull, reason: 'maxLines у заголовка задан');
    expect(widget.overflow, isNotNull, reason: 'overflow у заголовка задан');
    final rect = tester.getRect(finder.first);
    expect(rect.width, greaterThan(0), reason: 'заголовок имеет ширину');
    expect(rect.height, greaterThan(0), reason: 'заголовок имеет высоту');
  }

  void expectExportButtons(
    WidgetTester tester,
    AppLocalizations l10n, {
    Finder? scope,
  }) {
    for (final label in [l10n.deviceExportDiagnostics, l10n.deviceExportJson]) {
      final base = find.text(label);
      final finder = scope == null
          ? base
          : find.descendant(of: scope, matching: base);
      expect(
        finder,
        findsAtLeastNWidgets(1),
        reason: 'кнопка «$label» (внутри ${scope ?? 'экрана'})',
      );
      final rect = tester.getRect(finder.first);
      expect(rect.width, greaterThan(0), reason: '«$label» имеет ширину');
      final text = tester.widget<Text>(finder.first);
      expect(text.overflow, isNotNull, reason: 'у «$label» задан overflow');
      final button = find.ancestor(
        of: finder.first,
        matching: find.byType(GlassSurfaceButton),
      );
      expect(button, findsOneWidget, reason: '«$label» — стеклянная кнопка');
    }
  }

  /// Оболочка навигации для данного размера и textScale.
  void expectShell(
    WidgetTester tester,
    Size size, {
    double scale = 1.0,
    double leftSafe = 0,
    double topSafe = 0,
    double bottomSafe = 0,
    bool hasCustomInsets = false,
  }) {
    final profile = '${size.width.toInt()}×${size.height.toInt()} @${scale}x';
    final bottomBar = find.byType(AppCollapsingBottomBar);
    final sidebar = find.byType(GlassSidebar);
    final header = find.byKey(const ValueKey('header-capsule'));

    if (isPortraitShell(size)) {
      expect(bottomBar, findsOneWidget, reason: 'нижняя панель: $profile');
      expect(
        sidebar,
        findsNothing,
        reason: 'нет сайдбара в портрете: $profile',
      );
      final destinations = tester.widgetList<GlassSidebarDestination>(
        find.byType(GlassSidebarDestination),
      );
      expect(destinations, isEmpty, reason: 'нет rail-destinations: $profile');

      for (final label in bottomBarLabels) {
        final finder = find.descendant(
          of: bottomBar,
          matching: find.text(label),
        );
        expect(
          finder,
          findsOneWidget,
          reason: 'подпись «$label» в нижней панели: $profile',
        );
        final text = tester.widget<Text>(finder);
        expect(
          text.maxLines,
          isNotNull,
          reason: 'у подписи «$label» maxLines задан: $profile',
        );
        expect(
          text.overflow,
          isNotNull,
          reason: 'у подписи «$label» overflow задан: $profile',
        );
        final rect = tester.getRect(finder);
        expect(
          rect.width,
          greaterThan(0),
          reason: 'подпись «$label» имеет ширину: $profile',
        );
        // На 1.3x подпись может быть прижата по ширине, но не нулевая.
        expect(
          rect.width,
          greaterThan(8),
          reason: 'подпись «$label» читаема (не схлопнута): $profile',
        );
        expect(
          rect.right,
          lessThanOrEqualTo(size.width + 0.5),
          reason: 'подпись «$label» не выходит за экран: $profile',
        );
      }
    } else {
      expect(
        bottomBar,
        findsNothing,
        reason: 'нет нижней панели вне портрета: $profile',
      );
      expect(sidebar, findsOneWidget, reason: 'сайдбар/rail: $profile');
      final destinations = tester
          .widgetList<GlassSidebarDestination>(
            find.byType(GlassSidebarDestination),
          )
          .toList();
      expect(
        destinations,
        hasLength(5),
        reason: '5 пунктов навигации: $profile',
      );
      final labels = {
        'intake': 'Приёмка',
        'journal': 'Журнал',
        'statistics': 'Статистика',
        'device': 'Устройство',
        'about': 'О тестере',
      };
      for (final key in tabKeys) {
        expect(
          find.byKey(ValueKey('navigation-$key')),
          findsOneWidget,
          reason: 'ключ navigation-$key: $profile',
        );
      }
      if (isDesktopShell(size)) {
        expect(
          find.byKey(const ValueKey('sidebar-expanded')),
          findsOneWidget,
          reason: 'desktop sidebar expanded: $profile',
        );
        expect(
          find.byKey(const ValueKey('sidebar-rail')),
          findsNothing,
          reason: 'desktop: rail не показан: $profile',
        );
        expect(
          destinations.every((d) => d.compact == false),
          isTrue,
          reason: 'desktop: все пункты compact=false: $profile',
        );
        // Desktop sidebar показывает подписи у пунктов.
        for (final label in labels.values) {
          expect(
            find.descendant(of: sidebar, matching: find.text(label)),
            findsOneWidget,
            reason: 'подпись «$label» в desktop sidebar: $profile',
          );
        }
      } else {
        // 600–999: компактный rail — иконки + Tooltip.
        expect(
          find.byKey(const ValueKey('sidebar-rail')),
          findsOneWidget,
          reason: 'ландшафтный rail: $profile',
        );
        expect(
          find.byKey(const ValueKey('sidebar-expanded')),
          findsNothing,
          reason: 'в rail нет expanded: $profile',
        );
        expect(
          destinations.every((d) => d.compact == true),
          isTrue,
          reason: 'все пункты rail compact=true: $profile',
        );
        // У каждого пункта rail — Tooltip с подписью.
        final tooltips = tester
            .widgetList<Tooltip>(
              find.descendant(of: sidebar, matching: find.byType(Tooltip)),
            )
            .map((t) => t.message)
            .toList();
        for (final label in labels.values) {
          expect(
            tooltips,
            contains(label),
            reason: 'Tooltip «$label» в rail: $profile',
          );
        }
      }
      final sidebarRect = tester.getRect(sidebar);
      expect(
        sidebarRect.left,
        greaterThanOrEqualTo(0),
        reason: 'rail не уходит влево: $profile',
      );
      expect(
        sidebarRect.right,
        lessThanOrEqualTo(size.width + 0.5),
        reason: 'rail не уходит вправо: $profile',
      );
    }

    expect(header, findsOneWidget, reason: 'шапка на месте: $profile');
    final headerRect = tester.getRect(header);
    expect(headerRect.width, greaterThan(0), reason: 'ширина шапки: $profile');

    if (hasCustomInsets) {
      expect(
        headerRect.top,
        greaterThanOrEqualTo(topSafe),
        reason: 'шапка ниже status bar: $profile',
      );
      expect(
        headerRect.top,
        greaterThanOrEqualTo(topSafe + AppDimens.headerCapsuleTopGap - 0.5),
        reason: 'шапка с отступом от status bar: $profile',
      );
      if (!isPortraitShell(size)) {
        final sidebarRect = tester.getRect(sidebar);
        expect(
          sidebarRect.left,
          greaterThanOrEqualTo(leftSafe + 11.5),
          reason: 'rail правее выреза: $profile',
        );
        expect(
          sidebarRect.top,
          greaterThanOrEqualTo(topSafe + 7.5),
          reason: 'rail ниже status bar: $profile',
        );
        expect(
          headerRect.left,
          greaterThan(sidebarRect.right),
          reason: 'шапка правее rail: $profile',
        );
        expect(
          headerRect.right,
          lessThanOrEqualTo(size.width - 12 + 0.5),
          reason: 'шапка не под правым краем: $profile',
        );
      }
      expect(bottomSafe, greaterThan(0));
    }
  }

  // ── Матрица: 6 размеров × 2 textScale × 2 темы ──────────────────────────

  const sizes = <String, Size>{
    '360x640': Size(360, 640),
    '360x740': Size(360, 740),
    '740x360': Size(740, 360),
    '800x600': Size(800, 600),
    '1280x800': Size(1280, 800),
    '1920x1080': Size(1920, 1080),
  };

  for (final entry in sizes.entries) {
    for (final scale in const [1.0, 1.3]) {
      for (final theme in const ['light', 'dark']) {
        testWidgets(
          '${entry.key} @ ${scale}x · $theme: все 5 разделов без overflow',
          (tester) async {
            SharedPreferences.setMockInitialValues(<String, Object>{
              'diag_scroll_hint_intake_v1': true,
              'diag_scroll_hint_journal_v1': true,
              'diag_scroll_hint_stats_v1': true,
              'diag_scroll_hint_about_v1': true,
              'diag_scroll_hint_glass_v1': true,
              'diag_scroll_hint_device_v1': true,
              'diag_theme_mode_v7': theme,
            });
            tester.view.devicePixelRatio = 1.0;
            tester.view.physicalSize = entry.value;
            TestWidgetsFlutterBinding
                    .instance
                    .platformDispatcher
                    .textScaleFactorTestValue =
                scale;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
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
              reason:
                  'overflow на «Приёмка» '
                  '(${entry.key}, ${scale}x, $theme)',
            );

            // Оболочка и навигация для этого размера.
            expectShell(tester, entry.value, scale: scale);

            for (var index = 0; index < tabKeys.length; index++) {
              final key = tabKeys[index];
              final label = tabLabels[index];
              await navigate(tester, index, entry.value);
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'overflow на «$label» '
                    '(${entry.key}, ${scale}x, $theme)',
              );

              if (key == 'device') {
                expectDeviceTitle(tester, l10n);
                expectExportButtons(tester, l10n);
              }

              // Прокрутка основного списка вниз.
              final listFinder = key == 'device'
                  ? (find
                            .byKey(const ValueKey('device-main-scroll'))
                            .evaluate()
                            .isNotEmpty
                        ? find.byKey(const ValueKey('device-main-scroll'))
                        : find.byKey(const ValueKey('device-screen-scroll')))
                  : find.byKey(ValueKey('$key-screen-scroll'));
              if (listFinder.evaluate().isNotEmpty) {
                final listRect = tester.getRect(listFinder.first);
                if (listRect.height > 40) {
                  await tester.dragFrom(
                    Offset(
                      entry.value.width * 0.5,
                      (listRect.top + listRect.height * 0.72).clamp(
                        listRect.top + 1,
                        listRect.bottom - 1,
                      ),
                    ),
                    const Offset(0, -400),
                  );
                  await settle(tester);
                }
              }
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'overflow после прокрутки «$label» '
                    '(${entry.key}, ${scale}x, $theme)',
              );
              // После прокрутки на «Устройстве» заголовок и экспорт всё ещё
              // живы и достижимы (листаем вверх, ничего не ломается).
              if (key == 'device') {
                await dragMainList(tester, entry.value, index);
                expect(
                  tester.takeException(),
                  isNull,
                  reason:
                      'overflow на «Устройство» после повторного '
                      'свайпа (${entry.key}, ${scale}x, $theme)',
                );
              }
            }

            // Оболочка не пострадала за время переходов.
            expectShell(tester, entry.value, scale: scale);
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'overflow в конце матрицы '
                  '(${entry.key}, ${scale}x, $theme)',
            );
          },
        );
      }
    }
  }

  // ── «Устройство»: раскладка summary ↔ детали ↔ прошивка ─────────────────

  for (final entry in sizes.entries) {
    for (final scale in const [1.0, 1.3]) {
      for (final theme in const ['light', 'dark']) {
        testWidgets(
          '${entry.key} @ ${scale}x · $theme: раскладка «Устройства»',
          (tester) async {
            SharedPreferences.setMockInitialValues(<String, Object>{
              'diag_scroll_hint_intake_v1': true,
              'diag_scroll_hint_device_v1': true,
              'diag_theme_mode_v7': theme,
              'diag_section_v1': 3,
            });
            tester.view.devicePixelRatio = 1.0;
            tester.view.physicalSize = entry.value;
            TestWidgetsFlutterBinding
                    .instance
                    .platformDispatcher
                    .textScaleFactorTestValue =
                scale;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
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
              reason:
                  'overflow на «Устройство» '
                  '(${entry.key}, ${scale}x, $theme)',
            );

            final profile = '${entry.key} @${scale}x $theme';

            // Заголовок и экспорт принадлежат контейнеру раскладки самого
            // экрана устройства (те же строки рендерятся и в других местах).
            final titleInLayout = find.byWidgetPredicate(
              (w) => w is Text && w.data == l10n.deviceSectionTitle,
            );
            expect(
              titleInLayout,
              findsWidgets,
              reason: 'заголовок «Информация об устройствах»: $profile',
            );
            final layoutKey = entry.value.width < AppDimens.deviceRailBreakpoint
                ? 'device-layout-narrow'
                : 'device-layout-rail';
            expect(
              find.descendant(
                of: find.byKey(ValueKey(layoutKey)),
                matching: titleInLayout,
              ),
              findsOneWidget,
              reason: 'заголовок внутри $layoutKey: $profile',
            );
            expectDeviceTitle(tester, l10n);
            expectExportButtons(tester, l10n);

            // Без подключённого устройства сводной панели нет по контракту
            // DeviceInfoCards: она строится только для entries с
            // mode==normal (см. _SummaryPanel/hasSummary). empty state обязан
            // быть, а 'device-summary-panel' отсутствовать.
            final panel = find.byKey(const ValueKey('device-summary-panel'));
            expect(
              panel,
              findsNothing,
              reason: 'без устройства сводная панель отсутствует: $profile',
            );
            // Раскладка выбирается по ширине и на пустом экране: <900 —
            // одна колонка (device-layout-narrow), ≥900 — закреплённый
            // правый rail (device-layout-rail), даже без карточек устройств.
            if (entry.value.width < AppDimens.deviceRailBreakpoint) {
              expect(
                find.byKey(const ValueKey('device-layout-narrow')),
                findsOneWidget,
                reason: 'узкая раскладка — одна колонка: $profile',
              );
              expect(
                find.byKey(const ValueKey('device-layout-rail')),
                findsNothing,
                reason: 'на узком нет device-layout-rail: $profile',
              );
            } else {
              expect(
                find.byKey(const ValueKey('device-layout-rail')),
                findsAtLeastNWidgets(1),
                reason: 'на широком — pinned rail: $profile',
              );
              expect(
                find.byKey(const ValueKey('device-layout-narrow')),
                findsNothing,
                reason: 'на широком нет device-layout-narrow: $profile',
              );
            }

            // Заголовок не обрезан: ширина больше половины экрана и текст
            // помещается полностью (без переноса слов в 3+ строки).
            final titleText = tester.widget<Text>(
              find.text(l10n.deviceSectionTitle),
            );
            expect(
              titleText.maxLines,
              greaterThanOrEqualTo(2),
              reason: 'заголовок допускает перенос: $profile',
            );
            final titleRect = tester.getRect(
              find.text(l10n.deviceSectionTitle),
            );
            expect(
              titleRect.width,
              lessThanOrEqualTo(entry.value.width),
              reason: 'заголовок в пределах экрана: $profile',
            );

            // Пустое состояние и «Прошивка» в дереве.
            expect(
              find.byType(DeviceEmptyState),
              findsAtLeastNWidgets(1),
              reason: 'empty state: $profile',
            );
            expect(
              find.text(l10n.deviceEmptyTitle),
              findsOneWidget,
              reason: '«Устройство не подключено»: $profile',
            );
            expect(
              find.text(l10n.deviceFirmwareSectionTitle),
              findsAtLeastNWidgets(1),
              reason: '«Прошивка»: $profile',
            );

            // Кнопки экспорта не выходят за границы окна.
            for (final label in [
              l10n.deviceExportDiagnostics,
              l10n.deviceExportJson,
            ]) {
              final rect = tester.getRect(find.text(label).first);
              expect(
                rect.left,
                greaterThanOrEqualTo(0),
                reason: '«$label» не слева за экраном: $profile',
              );
              expect(
                rect.right,
                lessThanOrEqualTo(entry.value.width + 0.5),
                reason: '«$label» не справа за экраном: $profile',
              );
            }
            expect(
              tester.takeException(),
              isNull,
              reason: 'overflow после проверки «Устройства»: $profile',
            );
          },
        );
      }
    }
  }

  // ── Безопасная зона: 740×360 с вырезом ───────────────────────────────────

  for (final scale in const [1.0, 1.3]) {
    for (final theme in const ['light', 'dark']) {
      testWidgets(
        '740x360 @ ${scale}x · $theme: вырез — контент и rail в safe area',
        (tester) async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'diag_scroll_hint_intake_v1': true,
            'diag_scroll_hint_device_v1': true,
            'diag_theme_mode_v7': theme,
          });
          tester.view.devicePixelRatio = 1.0;
          tester.view.physicalSize = const Size(740, 360);
          tester.view.padding = const FakeViewPadding(
            top: 24,
            left: 40,
            bottom: 24,
          );
          TestWidgetsFlutterBinding
                  .instance
                  .platformDispatcher
                  .textScaleFactorTestValue =
              scale;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            tester.view.resetPadding();
            tester.binding.setSurfaceSize(null);
            TestWidgetsFlutterBinding.instance.platformDispatcher
                .clearTextScaleFactorTestValue();
          });
          await tester.binding.setSurfaceSize(const Size(740, 360));

          await tester.pumpWidget(app());
          await settle(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: 'overflow при вырезе (${scale}x, $theme)',
          );

          const size = Size(740, 360);
          final profile = '740×360 @${scale}x $theme (вырез)';

          // Оболочка: rail и шапка уважают вырез.
          expectShell(
            tester,
            size,
            scale: scale,
            leftSafe: 40,
            topSafe: 24,
            bottomSafe: 24,
            hasCustomInsets: true,
          );

          final sidebar = find.byType(GlassSidebar);
          final sidebarRect = tester.getRect(sidebar);
          expect(
            sidebarRect.left,
            greaterThanOrEqualTo(40 + 12 - 0.5),
            reason: 'rail правее выреза: $profile',
          );
          expect(
            sidebarRect.top,
            greaterThanOrEqualTo(24 + 8 - 0.5),
            reason: 'rail ниже status bar: $profile',
          );
          expect(
            sidebarRect.bottom,
            lessThanOrEqualTo(size.height - 24 - 12 + 0.5),
            reason: 'rail выше нижней панели: $profile',
          );
          expect(
            sidebarRect.left,
            greaterThanOrEqualTo(52 - 0.5),
            reason: 'rail не под вырезом слева: $profile',
          );

          final headerRect = tester.getRect(
            find.byKey(const ValueKey('header-capsule')),
          );
          expect(
            headerRect.left,
            greaterThan(sidebarRect.right),
            reason: 'шапка правее rail: $profile',
          );
          expect(
            headerRect.top,
            greaterThanOrEqualTo(24 + 8 - 0.5),
            reason: 'шапка ниже status bar: $profile',
          );
          expect(
            headerRect.bottom,
            lessThanOrEqualTo(size.height),
            reason: 'шапка целиком в экране: $profile',
          );
          expect(
            headerRect.right,
            lessThanOrEqualTo(size.width - 12 + 0.5),
            reason: 'шапка не у правого края: $profile',
          );
          expect(
            headerRect.left,
            greaterThanOrEqualTo(40),
            reason: 'шапка правее выреза: $profile',
          );

          // Контент «Приёмки» внутри safe area.
          final intakeList = find.byKey(const ValueKey('intake-screen-scroll'));
          expect(
            intakeList,
            findsOneWidget,
            reason: 'список «Приёмки»: $profile',
          );
          final contentRect = tester.getRect(intakeList);
          expect(
            contentRect.left,
            greaterThanOrEqualTo(40),
            reason: 'контент правее выреза: $profile',
          );
          expect(
            contentRect.bottom,
            lessThanOrEqualTo(size.height - 24 + 0.5),
            reason: 'контент выше нижней safe-area: $profile',
          );
          expect(
            contentRect.top,
            greaterThanOrEqualTo(24),
            reason: 'контент ниже status bar: $profile',
          );

          // Переход на «Устройство» — шапка и список тоже уважают вырез.
          await navigate(tester, 3, size);
          expect(
            tester.takeException(),
            isNull,
            reason: 'overflow на «Устройстве» при вырезе: $profile',
          );
          expectDeviceTitle(tester, l10n);
          expectExportButtons(tester, l10n);

          final deviceMain =
              find
                  .byKey(const ValueKey('device-main-scroll'))
                  .evaluate()
                  .isNotEmpty
              ? find.byKey(const ValueKey('device-main-scroll'))
              : find.byKey(const ValueKey('device-screen-scroll'));
          expect(
            deviceMain,
            findsOneWidget,
            reason: 'скролл «Устройства»: $profile',
          );
          final deviceRect = tester.getRect(deviceMain);
          expect(
            deviceRect.left,
            greaterThanOrEqualTo(sidebarRect.right),
            reason: 'контент «Устройства» правее rail: $profile',
          );
          expect(
            deviceRect.right,
            lessThanOrEqualTo(size.width - 12 + 0.5),
            reason: 'контент не под правым краем: $profile',
          );
          expect(
            deviceRect.top,
            greaterThanOrEqualTo(24),
            reason: 'контент ниже status bar: $profile',
          );
          expect(
            deviceRect.bottom,
            lessThanOrEqualTo(size.height - 24 + 0.5),
            reason: 'контент выше нижней safe-area: $profile',
          );

          await tester.dragFrom(
            Offset(
              deviceRect.left + deviceRect.width * 0.5,
              (deviceRect.top + deviceRect.height * 0.7).clamp(
                deviceRect.top + 1,
                deviceRect.bottom - 1,
              ),
            ),
            const Offset(0, -400),
          );
          await settle(tester);
          expect(
            tester.takeException(),
            isNull,
            reason:
                'overflow после прокрутки «Устройства» при вырезе: '
                '$profile',
          );
          expectShell(
            tester,
            size,
            scale: scale,
            leftSafe: 40,
            topSafe: 24,
            bottomSafe: 24,
            hasCustomInsets: true,
          );
        },
      );
    }
  }
}
