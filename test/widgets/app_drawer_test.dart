import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:phone_intake_flutter/widgets/theme_reveal.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Finder revealPainter = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is RevealSnapshotPainter,
);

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

  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('Not found: $finder');
  }

  Future<void> openDrawer(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('header-menu')));
    await tester.pumpAndSettle();
  }

  testWidgets('hamburger opens the drawer with all sections', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await openDrawer(tester);
    expect(find.text('Меню'), findsNothing);
    // All five destinations; «Приёмка» comes from the drawer tile itself.
    // Scoped to the panel: the collapsed bottom bar keeps its faded tabs
    // inside the morphing surface, so the labels exist twice on screen.
    final panel = find.byKey(const ValueKey('drawer-panel'));
    expect(
      find.descendant(of: panel, matching: find.text('Приёмка')),
      findsOneWidget,
    );
    for (final label in ['Журнал', 'Статистика', 'Устройство', 'О тестере']) {
      expect(
        find.descendant(of: panel, matching: find.text(label)),
        findsOneWidget,
      );
    }
    // The panel hangs from the top, directly under the hamburger (capsule
    // top gap + capsule height + an 8 px gap), never vertically centered.
    final panelTop = tester
        .getTopLeft(find.byKey(const ValueKey('drawer-panel')))
        .dy;
    expect(panelTop, lessThan(120));
  });

  testWidgets('tap outside the drawer closes it; selection switches', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await openDrawer(tester);
    await tester.tap(find.text('Устройство'));
    await tester.pumpAndSettle();
    // The drawer route is gone and the device section is on screen.
    expect(find.text('Информация об устройствах'), findsOneWidget);
    expect(find.text('Прошивка'), findsOneWidget);
    expect(find.text('Устройство не подключено'), findsOneWidget);

    // The choice survives a restart (diag_section_v1).
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt('diag_section_v1'), 3);
  });

  testWidgets('Escape closes the drawer without switching', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await openDrawer(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('drawer-panel')), findsNothing);
    // Still on intake: the choice storage stays empty.
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt('diag_section_v1'), isNull);
  });

  testWidgets('the bottom bar collapses into a bubble while open', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);
    await openDrawer(tester);
    expect(find.byKey(const ValueKey('bottom-bar')), findsNothing);
    expect(find.byKey(const ValueKey('bottom-bar-bubble')), findsOneWidget);
    // The bubble sits pinned to the bottom-right corner (FAB placement),
    // never in the middle of the screen.
    final bubbleRect = tester.getRect(
      find.byKey(const ValueKey('bottom-bar-bubble')),
    );
    expect(bubbleRect.right, greaterThan(480 - 120));
    expect(bubbleRect.bottom, greaterThan(900 - 120));

    // A tap on the bubble — under the scrim — closes the drawer.
    await tester.tap(find.byKey(const ValueKey('bottom-bar-bubble')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bottom-bar-bubble')), findsNothing);
    expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);
  });

  testWidgets('the drawer opens as a stagger, not a circle reveal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await tester.tap(find.byKey(const ValueKey('header-menu')));
    // Mid-flight: no circular reveal anywhere, the panel is up, and the
    // rows lead top-down — the first row is closer to its resting offset
    // than the last one. The first pump installs the route, the second
    // advances its controller.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(revealPainter, findsNothing);
    expect(find.byKey(const ValueKey('drawer-panel')), findsOneWidget);
    // Scoped to the panel: the labels also exist in the bottom bar while
    // its collapse cross-fade is still running.
    double slideDy(String label) => tester
        .widget<SlideTransition>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byKey(const ValueKey('drawer-panel')),
                  matching: find.text(label),
                ),
                matching: find.byType(SlideTransition),
              )
              .first,
        )
        .position
        .value
        .dy;
    final topRow = slideDy('Приёмка');
    final bottomRow = slideDy('О тестере');
    expect(topRow, lessThan(bottomRow), reason: 'rows appear top-down');

    await tester.pumpAndSettle();
    expect(revealPainter, findsNothing);
    expect(slideDy('Приёмка'), 0);
    expect(slideDy('О тестере'), 0);

    // Closing reverses the stagger: the bottom row leaves before the top.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(revealPainter, findsNothing);
    expect(
      slideDy('О тестере'),
      greaterThan(slideDy('Приёмка')),
      reason: 'rows leave bottom-up',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('drawer-panel')), findsNothing);
  });

  testWidgets('the last visited section reopens on launch', (tester) async {
    SharedPreferences.setMockInitialValues({'diag_section_v1': 3});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Информация об устройствах'));
    // The device section is the initial screen, not intake.
    expect(find.text('Информация об устройствах'), findsOneWidget);
    expect(find.text('Устройство не подключено'), findsOneWidget);
  });
}
