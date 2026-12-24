import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Адаптивная оболочка: одна шапка на всех размерах, прокручиваемый
/// сайдбар в невысоком landscape с учётом WindowInsets, независимый скролл
/// контента и авто-прокрутка выбранного пункта.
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
    for (var frame = 0; frame < 14; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('landscape phone: sidebar scrolls, respects safe area and keeps '
      'content scroll independent', (tester) async {
    SharedPreferences.setMockInitialValues({
      'diag_scroll_hint_intake_v1': true,
      'diag_scroll_hint_about_v1': true,
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24, left: 40, bottom: 24);
    tester.view.systemGestureInsets = const FakeViewPadding(bottom: 16);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPadding();
      tester.view.resetSystemGestureInsets();
    });
    await tester.binding.setSurfaceSize(const Size(900, 380));

    await tester.pumpWidget(app());
    await settle(tester);

    final header = find.byKey(const ValueKey('header-capsule'));
    final sidebar = find.byType(GlassSidebar);
    final sidebarList = find.byKey(const ValueKey('sidebar-list'));
    expect(header, findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(sidebar, findsOneWidget);
    expect(sidebarList, findsOneWidget);
    expect(find.byType(AppCollapsingBottomBar), findsNothing);

    final sidebarRect = tester.getRect(sidebar);
    final headerRect = tester.getRect(header);
    // Safe-area left/status-bar insets are applied to both surfaces.
    expect(sidebarRect.left, greaterThanOrEqualTo(40 + 12));
    expect(sidebarRect.top, greaterThanOrEqualTo(24 + 8));
    expect(headerRect.top, greaterThanOrEqualTo(24 + 8));
    expect(headerRect.left, greaterThan(sidebarRect.right));

    final sidebarScrollable = tester.state<ScrollableState>(
      find.descendant(of: sidebarList, matching: find.byType(Scrollable)),
    );
    expect(
      sidebarScrollable.position.maxScrollExtent,
      greaterThan(0),
      reason: 'five destinations must not fit into a 380 dp tall phone',
    );

    final contentList = find.byKey(const ValueKey('intake-screen-scroll'));
    final contentScrollable = tester.state<ScrollableState>(
      find.descendant(of: contentList, matching: find.byType(Scrollable)).first,
    );
    final sidebarBefore = sidebarScrollable.position.pixels;
    await tester.drag(contentList, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(
      sidebarScrollable.position.pixels,
      sidebarBefore,
      reason: 'scrolling the main content must not scroll the menu',
    );
    final contentBefore = contentScrollable.position.pixels;
    await tester.drag(sidebarList, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(
      contentScrollable.position.pixels,
      contentBefore,
      reason: 'scrolling the menu must not scroll the main content',
    );

    // Reach the bottom destination through the sidebar's own scroll.
    await tester.drag(sidebarList, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-about')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: header,
        matching: find.textContaining('Версия приложения'),
      ),
      findsOneWidget,
    );

    // Scroll the menu back to the top, then switch selection with a page
    // swipe: the selected «Устройство» row must be brought into view again.
    await tester.drag(sidebarList, const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      Offset(sidebarRect.right + 220, 200),
      const Offset(220, 0),
    );
    await tester.pumpAndSettle();
    final deviceRow = find.byKey(const ValueKey('navigation-device'));
    expect(deviceRow, findsOneWidget);
    final deviceRect = tester.getRect(deviceRow);
    final viewport = tester.getRect(sidebarList);
    expect(deviceRect.top, greaterThanOrEqualTo(viewport.top - 0.5));
    expect(deviceRect.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('portrait, landscape and desktop share one header capsule', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final entry in const {
      'portrait': Size(360, 740),
      'landscape': Size(740, 360),
      'desktop': Size(1280, 900),
    }.entries) {
      SharedPreferences.setMockInitialValues({
        'diag_scroll_hint_intake_v1': true,
      });
      await tester.binding.setSurfaceSize(entry.value);
      await tester.pumpWidget(app());
      await settle(tester);

      final header = find.byKey(const ValueKey('header-capsule'));
      expect(header, findsOneWidget, reason: entry.key);
      // The hamburger lives in the header ONLY in the bottom-bar shell
      // (portrait < 600 dp, R2): the desktop sidebar folds by width and the
      // landscape rail needs no menu.
      expect(
        find.byKey(const ValueKey('header-menu')),
        entry.key == 'portrait' ? findsOneWidget : findsNothing,
        reason: entry.key,
      );
      expect(find.byType(AppBar), findsNothing);
      expect(tester.getRect(header).height, AppDimens.headerCapsuleHeight);
      expect(
        find.descendant(of: header, matching: find.text('Диагностика')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('0 / 8')),
        findsOneWidget,
      );
      if (entry.key == 'desktop') {
        // Desktop: permanent sidebar (expanded) and no bottom bar.
        expect(find.byType(GlassSidebar), findsOneWidget);
        expect(find.byKey(const ValueKey('sidebar-expanded')), findsOneWidget);
        expect(find.byType(AppCollapsingBottomBar), findsNothing);
      } else if (entry.key == 'landscape') {
        // Phone landscape: compact, scrollable icon rail; no bottom bar.
        expect(find.byType(GlassSidebar), findsOneWidget);
        expect(find.byKey(const ValueKey('sidebar-rail')), findsOneWidget);
        expect(find.byType(AppCollapsingBottomBar), findsNothing);
        final destinations = tester
            .widgetList<GlassSidebarDestination>(
              find.byType(GlassSidebarDestination),
            )
            .toList();
        expect(destinations, hasLength(5));
        expect(destinations.every((d) => d.compact), isTrue);
      } else {
        // Phone portrait: bottom bar with four labelled destinations; the
        // section «Устройство» is reachable only through the drawer (R2),
        // so it has no bar tab.
        expect(find.byType(GlassSidebar), findsNothing);
        expect(find.byType(AppCollapsingBottomBar), findsOneWidget);
        final destinations = tester.widgetList<GlassSidebarDestination>(
          find.byType(GlassSidebarDestination),
        );
        expect(destinations, isEmpty);
        for (final label in const [
          'Приёмка',
          'Журнал',
          'Статистика',
          'О тестере',
        ]) {
          expect(
            find.descendant(
              of: find.byType(AppCollapsingBottomBar),
              matching: find.text(label),
            ),
            findsOneWidget,
            reason: 'portrait bottom bar must label «$label»',
          );
        }
        expect(
          find.byKey(const ValueKey('bottom-nav-device')),
          findsNothing,
          reason: '«Устройство» must not be a bar tab in portrait',
        );
      }
      expect(tester.takeException(), isNull, reason: entry.key);
    }
  });
}
