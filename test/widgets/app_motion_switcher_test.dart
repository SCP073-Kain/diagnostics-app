import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';

Widget harness(
  ValueNotifier<int> index, {
  List<int> order = const [0, 1, 2, 4],
  bool reduceMotion = false,
  bool disableAnimations = false,
}) {
  return AppAccessibility(
    reduceMotion: reduceMotion,
    reduceTransparency: false,
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (context, value, _) => AppMotionSwitcher(
              index: value,
              swipeOrder: order,
              onIndexChanged: (next) => index.value = next,
              builder: (context, page) => ColoredBox(
                color: Colors.primaries[page % Colors.primaries.length],
                child: Center(child: Text('page-$page')),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('horizontal drag pulls the neighbour page and commits', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(0);
    await tester.pumpWidget(harness(index));
    await tester.pump();

    final start = tester.getCenter(find.text('page-0'));
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump();
    expect(find.text('page-1'), findsOneWidget);
    expect(tester.getCenter(find.text('page-0')).dx, lessThan(start.dx));
    expect(tester.getCenter(find.text('page-1')).dx, greaterThan(start.dx));

    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(index.value, 1);
    expect(find.text('page-1'), findsOneWidget);
    expect(find.text('page-0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipe order skips the drawer-only device page on narrow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(2);
    await tester.pumpWidget(harness(index));
    await tester.pump();

    await tester.dragFrom(
      tester.getCenter(find.text('page-2')),
      const Offset(-160, 0),
    );
    await tester.pumpAndSettle();
    expect(index.value, 4);
    expect(find.text('page-3'), findsNothing);

    // At the last page a further left swipe resists and returns.
    await tester.dragFrom(
      tester.getCenter(find.text('page-4')),
      const Offset(-160, 0),
    );
    await tester.pumpAndSettle();
    expect(index.value, 4);
    expect(find.text('page-4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipe right returns to the previous page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(1);
    await tester.pumpWidget(harness(index));
    await tester.pump();

    await tester.dragFrom(
      tester.getCenter(find.text('page-1')),
      const Offset(160, 0),
    );
    await tester.pumpAndSettle();
    expect(index.value, 0);
    expect(find.text('page-0'), findsOneWidget);
  });

  testWidgets('programmatic switch actually animates through both pages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(0);
    await tester.pumpWidget(harness(index));
    await tester.pump();

    index.value = 1;
    await tester.pump();
    // The new page starts transparent/offset while the old one is still
    // painted: the switch is no longer a no-op.
    expect(find.text('page-0'), findsOneWidget);
    expect(find.text('page-1'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('page-0'), findsOneWidget);
    expect(find.text('page-1'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('page-0'), findsNothing);
    expect(find.text('page-1'), findsOneWidget);
  });

  testWidgets('reduce motion switches instantly but keeps the result', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(0);
    await tester.pumpWidget(harness(index, reduceMotion: true));
    await tester.pump();

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('page-0')),
    );
    await gesture.moveBy(const Offset(-200, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(index.value, 1);
    expect(find.text('page-1'), findsOneWidget);
    expect(find.text('page-0'), findsNothing);
  });

  testWidgets('a short fast flick commits by velocity', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final index = ValueNotifier<int>(0);
    await tester.pumpWidget(harness(index));
    await tester.pump();

    await tester.flingFrom(
      tester.getCenter(find.text('page-0')),
      const Offset(-60, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(index.value, 1);
  });
}
