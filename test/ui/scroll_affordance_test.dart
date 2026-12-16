import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/ui/scroll_affordance.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget body, {bool reduceMotion = false}) => AppAccessibility(
  reduceMotion: reduceMotion,
  reduceTransparency: false,
  child: MaterialApp(home: Scaffold(body: body)),
);

ListView _list(ScrollController controller, {int count = 60}) =>
    ListView.builder(
      controller: controller,
      itemCount: count,
      itemBuilder: (context, index) =>
          SizedBox(height: 40, child: Text('item $index')),
    );

void main() {
  testWidgets('edge fades follow the scroll position', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ScrollController();
    await tester.pumpWidget(
      _wrap(
        ScrollAffordance(
          controller: controller,
          hintKey: 'fade-test',
          child: _list(controller),
        ),
      ),
    );
    await tester.pump();

    final state = tester.state<ScrollAffordanceState>(
      find.byType(ScrollAffordance),
    );
    // At the top: no fade before, hidden content after.
    expect(state.edges.value.hasContentBefore, isFalse);
    expect(state.edges.value.hasContentAfter, isTrue);
    expect(find.byType(ShaderMask), findsOneWidget);

    controller.jumpTo(300);
    await tester.pump();
    expect(state.edges.value.hasContentBefore, isTrue);
    expect(state.edges.value.hasContentAfter, isTrue);

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    // At the end: no fade after, hidden content before.
    expect(state.edges.value.hasContentAfter, isFalse);
    expect(state.edges.value.hasContentBefore, isTrue);

    controller.jumpTo(0);
    await tester.pump();
    expect(state.edges.value.hasContentBefore, isFalse);
  });

  testWidgets('no fade when the content fits the viewport', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ScrollController();
    await tester.pumpWidget(
      _wrap(
        ScrollAffordance(
          controller: controller,
          child: SingleChildScrollView(
            controller: controller,
            child: const SizedBox(height: 400, width: 400),
          ),
        ),
      ),
    );
    await tester.pump();

    // The mask layer stays mounted (stable tree shape) but both edges
    // report no hidden content, so the gradient is an identity mask.
    expect(find.byType(ShaderMask), findsOneWidget);
    final state = tester.state<ScrollAffordanceState>(
      find.byType(ScrollAffordance),
    );
    expect(state.edges.value.hasContentBefore, isFalse);
    expect(state.edges.value.hasContentAfter, isFalse);
  });

  testWidgets('one-time nudge shifts and springs back, shown once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ScrollController();

    Widget build() => _wrap(
      ScrollAffordance(
        key: UniqueKey(),
        controller: controller,
        hintKey: 'nudge-test',
        child: _list(controller),
      ),
    );

    await tester.pumpWidget(build());
    // Give the first frame's microtask-driven metrics notification a few
    // frames to settle before the nudge starts moving.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.offset, greaterThan(0));

    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(controller.offset, closeTo(0, 1));

    // Reopening the screen must not repeat the hint.
    await tester.pumpWidget(build());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.offset, closeTo(0, 1));

    // ...and the flag is persisted.
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('diag_scroll_hint_nudge-test_v1'), isTrue);
  });

  testWidgets('reduce motion disables the nudge', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ScrollController();
    await tester.pumpWidget(
      _wrap(
        reduceMotion: true,
        ScrollAffordance(
          controller: controller,
          hintKey: 'nudge-reduced',
          child: _list(controller),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.offset, 0);
  });

  testWidgets('snaps to the nearest item boundary on release', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ScrollController();
    await tester.pumpWidget(
      _wrap(
        ScrollAffordance(
          controller: controller,
          snapItemExtent: 60,
          child: _list(controller, count: 20),
        ),
      ),
    );
    await tester.pump();
    // 90 is between the 60 and 120 boundaries.
    controller.jumpTo(90);
    await tester.pump();

    // A short slow drag downwards (low release velocity).
    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(0, 5));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(0, 5));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Released at 75; the nearest boundary is 60.
    expect(controller.offset, closeTo(60, 1));
  });
}
