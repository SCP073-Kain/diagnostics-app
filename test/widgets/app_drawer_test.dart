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

  testWidgets('hamburger opens the drawer with all sections', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await openDrawer(tester);
    expect(find.text('Меню'), findsNothing);
    // All five destinations; «Приёмка» comes from the drawer tile itself.
    expect(find.text('Приёмка'), findsOneWidget);
    for (final label in ['Журнал', 'Статистика', 'Устройство', 'О тестере']) {
      expect(find.text(label), findsOneWidget);
    }
    // The panel hangs from the top, directly under the hamburger (capsule
    // top gap + capsule height + an 8 px gap), never vertically centered.
    final panelTop =
        tester.getTopLeft(find.byKey(const ValueKey('drawer-panel'))).dy;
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

    // A tap on the bubble — under the scrim — closes the drawer.
    await tester.tap(find.byKey(const ValueKey('bottom-bar-bubble')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bottom-bar-bubble')), findsNothing);
    expect(find.byKey(const ValueKey('bottom-bar')), findsOneWidget);
  });

  testWidgets('the drawer opens with a circle reveal from the hamburger', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await pumpUntil(tester, find.text('Приёмка'));

    await tester.tap(find.byKey(const ValueKey('header-menu')));
    // Mid-flight: the route paints the pre-open snapshot and the circle
    // grows from the menu button (the same reveal as the theme switch).
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(revealPainter, findsOneWidget);
    // The panel is beneath the snapshot already, and settles revealed.
    expect(find.byKey(const ValueKey('drawer-panel')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(revealPainter, findsNothing);

    // Closing reverses the circle for the duration of the exit transition.
    await tester.tap(find.byKey(const ValueKey('drawer-intake')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(revealPainter, findsOneWidget);
    await tester.pumpAndSettle();
    expect(revealPainter, findsNothing);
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
