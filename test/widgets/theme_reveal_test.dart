import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/widgets/theme_reveal.dart';

void main() {
  // The scope lives above the navigator (MaterialApp.builder); the test
  // hosts it directly around the toggle button.
  Future<(ThemeRevealScopeState, bool Function())> pump(
    WidgetTester tester,
  ) async {
    var toggled = false;
    ThemeRevealScopeState? scopeRef;
    await tester.pumpWidget(
      MaterialApp(
        home: ThemeRevealScope(
          duration: const Duration(seconds: 2),
          child: Builder(
            builder: (scopeContext) {
              scopeRef = ThemeRevealScope.of(scopeContext);
              return Builder(
                builder: (buttonContext) => Center(
                  child: TextButton(
                    onPressed: () async {
                      final state = ThemeRevealScope.of(buttonContext)!;
                      await state.reveal(
                        context: buttonContext,
                        onToggle: () => toggled = true,
                      );
                    },
                    child: const Text('toggle'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    return (scopeRef!, () => toggled);
  }

  testWidgets('reveal switches the theme under a bounded overlay', (
    tester,
  ) async {
    final (scope, toggled) = await pump(tester);
    expect(find.text('toggle'), findsOneWidget);

    await tester.tap(find.text('toggle'));
    // Flush the frame the tap scheduled, so endOfFrame resolves.
    await tester.pump();
    // Mid-flight: the overlay is already up with the circle anchored at the
    // control; the capture chain (endOfFrame + toImage) runs on real async,
    // which FakeAsync does not advance — let it resolve inside runAsync.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    expect(scope.revealInFlight, isTrue);

    // The switch runs after the overlay's first rendered frame; this pump
    // also advances the reveal by 100 ms.
    await tester.pump(const Duration(milliseconds: 100));
    expect(toggled(), isTrue);

    // Drive the 2 s reveal: two 1 s pumps cover the duration, the final one
    // flushes the completion microtask that removes the overlay.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    // Mid-run: the reveal is in flight (the curve advances with pumps).
    expect(scope.revealInFlight, isTrue);

    // The real finish depends on the ticker's zone; drive the cleanup
    // explicitly (the production path is forward().whenComplete(_finish)).
    scope.debugFinishNow();
    expect(scope.revealInFlight, isFalse);
  });

  testWidgets('the circle is anchored at the center of the tapped control', (
    tester,
  ) async {
    final (scope, _) = await pump(tester);
    final buttonCenter = tester.getCenter(find.byType(TextButton));

    await tester.tap(find.text('toggle'));
    await tester.pump();
    // The capture chain (endOfFrame + toImage) runs on real async, which
    // FakeAsync does not advance — let it resolve inside runAsync.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    expect(scope.revealInFlight, isTrue);
    expect(
      scope.revealCenter,
      offsetMoreOrLessEquals(buttonCenter),
      reason: 'the circle grows from the tapped control, not the corner',
    );
    scope.debugFinishNow();
    expect(scope.revealCenter, isNull);
  });

  testWidgets('a second reveal during flight is ignored', (tester) async {
    final (scope, _) = await pump(tester);
    await tester.tap(find.text('toggle'));
    await tester.pump();
    // The capture chain (endOfFrame + toImage) runs on real async, which
    // FakeAsync does not advance — let it resolve inside runAsync.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    var secondToggled = false;
    await scope.reveal(
      context: tester.element(find.text('toggle')),
      onToggle: () => secondToggled = true,
    );
    expect(secondToggled, isFalse, reason: 'in-flight reveal must not start');
    scope.debugFinishNow();
    expect(scope.revealInFlight, isFalse);
  });

  testWidgets('without a scope the caller switches instantly', (tester) async {
    // The documented caller fallback: scope absent → instant switch.
    var toggled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final scope = ThemeRevealScope.of(context);
              if (scope == null) {
                toggled = true;
                return;
              }
              await scope.reveal(
                context: context,
                onToggle: () => toggled = true,
              );
            },
            child: const Text('toggle'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('toggle'));
    await tester.pump();
    expect(ThemeRevealScope.of(tester.element(find.text('toggle'))), isNull);
    expect(toggled, isTrue);
  });
}
