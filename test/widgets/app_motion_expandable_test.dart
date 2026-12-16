import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';

Widget _wrap(Widget body, {bool reduceMotion = false}) => AppAccessibility(
  reduceMotion: reduceMotion,
  reduceTransparency: false,
  child: MaterialApp(home: Scaffold(body: body)),
);

void main() {
  group('AppAnimatedCollapse', () {
    const contentKey = ValueKey('content');

    testWidgets('spring-driven expand and collapse', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const AppAnimatedCollapse(
            expanded: false,
            child: SizedBox(
              key: contentKey,
              height: 100,
              width: 100,
              child: Text('inner'),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AppAnimatedCollapse)).height,
        moreOrLessEquals(0, epsilon: 0.5),
      );

      // Expanding: starts from the current value, not from the target.
      await tester.pumpWidget(
        _wrap(
          const AppAnimatedCollapse(
            expanded: true,
            child: SizedBox(
              key: contentKey,
              height: 100,
              width: 100,
              child: Text('inner'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      final midHeight = tester.getSize(find.byType(AppAnimatedCollapse)).height;
      expect(midHeight, greaterThan(0));
      expect(midHeight, lessThan(100));

      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppAnimatedCollapse)).height,
        moreOrLessEquals(100, epsilon: 0.5),
      );

      // Collapsing back.
      await tester.pumpWidget(
        _wrap(
          const AppAnimatedCollapse(
            expanded: false,
            child: SizedBox(
              key: contentKey,
              height: 100,
              width: 100,
              child: Text('inner'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppAnimatedCollapse)).height,
        moreOrLessEquals(0, epsilon: 0.5),
      );
    });

    testWidgets('retargeting mid-animation stays interruptible', (
      tester,
    ) async {
      Widget panel(bool expanded) => _wrap(
        AppAnimatedCollapse(
          expanded: expanded,
          child: const SizedBox(
            key: contentKey,
            height: 100,
            width: 100,
            child: Text('inner'),
          ),
        ),
      );

      await tester.pumpWidget(panel(false));
      await tester.pumpWidget(panel(true));
      await tester.pump(const Duration(milliseconds: 60));
      // Flip the target in the middle of the spring motion.
      await tester.pumpWidget(panel(false));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppAnimatedCollapse)).height,
        moreOrLessEquals(0, epsilon: 0.5),
      );
    });

    testWidgets('reduce motion: short crossfade without a spring', (
      tester,
    ) async {
      Widget panel(bool expanded) => _wrap(
        reduceMotion: true,
        AppAnimatedCollapse(
          expanded: expanded,
          child: const SizedBox(
            key: contentKey,
            height: 100,
            width: 100,
            child: Text('inner'),
          ),
        ),
      );

      await tester.pumpWidget(panel(false));
      await tester.pumpWidget(panel(true));
      // motionFast (160 ms) is done after 180 ms; a standard spring would
      // still be moving.
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        tester.getSize(find.byType(AppAnimatedCollapse)).height,
        moreOrLessEquals(100, epsilon: 0.5),
      );
    });
  });

  group('AppExpandablePanel', () {
    Widget panel({
      Widget? summary,
      bool? expanded,
      ValueChanged<bool>? onChanged,
    }) => AppExpandablePanel(
      title: const Text('Panel'),
      summary: summary,
      expanded: expanded,
      onChanged: onChanged,
      child: const Text('CONTENT'),
    );

    testWidgets('header tap expands and collapses; summary is visible', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(child: panel(summary: const Text('SUMMARY'))),
        ),
      );
      expect(find.text('SUMMARY'), findsOneWidget);

      final collapsedHeight = tester
          .getSize(find.byType(AppExpandablePanel))
          .height;
      await tester.tap(find.text('Panel'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final expandedHeight = tester
          .getSize(find.byType(AppExpandablePanel))
          .height;
      expect(expandedHeight, greaterThan(collapsedHeight));

      await tester.tap(find.text('Panel'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppExpandablePanel)).height,
        moreOrLessEquals(collapsedHeight, epsilon: 0.5),
      );
    });

    testWidgets('expansion state survives a parent rebuild', (tester) async {
      await tester.pumpWidget(
        _wrap(SingleChildScrollView(child: panel(summary: const Text('SUM')))),
      );
      await tester.tap(find.text('Panel'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final expandedHeight = tester
          .getSize(find.byType(AppExpandablePanel))
          .height;

      // Rebuild with a different summary: same element position, so the
      // State — and the expansion — must survive.
      await tester.pumpWidget(
        _wrap(SingleChildScrollView(child: panel(summary: const Text('SUM2')))),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppExpandablePanel)).height,
        expandedHeight,
      );
    });

    testWidgets('controlled mode reports the request but does not expand', (
      tester,
    ) async {
      var requested = <bool>[];
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: panel(expanded: false, onChanged: requested.add),
          ),
        ),
      );
      final collapsedHeight = tester
          .getSize(find.byType(AppExpandablePanel))
          .height;

      await tester.tap(find.text('Panel'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(requested, [true]);
      // Still collapsed: the parent owns the state.
      expect(
        tester.getSize(find.byType(AppExpandablePanel)).height,
        collapsedHeight,
      );

      // Parent flips the state: the panel follows immediately.
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: panel(expanded: true, onChanged: requested.add),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(AppExpandablePanel)).height,
        greaterThan(collapsedHeight),
      );
    });

    testWidgets('reduce motion still collapses quickly on toggle', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          reduceMotion: true,
          const AppExpandablePanel(
            title: Text('Panel'),
            child: Text('CONTENT'),
          ),
        ),
      );
      await tester.tap(find.text('Panel'));
      // motionFast is done well before 300 ms — no spring lingering.
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.getSize(find.byType(AppExpandablePanel)).height,
        greaterThan(60),
      );
    });
  });
}
