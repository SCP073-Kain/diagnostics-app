import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/ui/scroll_affordance.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:phone_intake_flutter/widgets/overlays/overlay_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ПРАВКА 1 integration coverage: nothing scrolls horizontally in the answer
/// rows, the glass settings list survives landscape, screen lists get the
/// shared scroll affordance, and screen content clears the bottom bar.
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

  /// A quiet app: one-time scroll hints are pre-marked so the nudges never
  /// shift content while a test taps something.
  Widget app([Map<String, Object> extraPreferences = const {}]) {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> seedPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'diag_scroll_hint_intake_v1': true,
      'diag_scroll_hint_journal_v1': true,
      'diag_scroll_hint_stats_v1': true,
      'diag_scroll_hint_about_v1': true,
      'diag_scroll_hint_glass_v1': true,
      ...values,
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  bool withinHorizontally(Rect rect, double width) =>
      rect.left >= -0.1 && rect.right <= width + 0.1;

  /// Reveals [finder] for a tap: `ensureVisible` aligns the target with the
  /// viewport top, which the floating header capsule overlays; aligning at
  /// 0.3 of the viewport keeps the target clear of the capsule.
  Future<void> revealForTap(WidgetTester tester, Finder finder) async {
    // The screen lists are lazy and a fast fling skips past an item between
    // frames: drag in small steps until the target mounts. No animation
    // duration: a driven scroll would need pumped frames to complete, and
    // awaiting it deadlocks the test clock. Jump, then settle.
    for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.3);
    await tester.pumpAndSettle();
  }

  testWidgets('answer choices fit a 360 px viewport without any clipping', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    final complaintChip = find.text('Не заряжается').first;
    await revealForTap(tester, complaintChip);
    await tester.tap(complaintChip);
    await tester.pumpAndSettle();

    final question = find.text('Характер тока на тестере');
    expect(question, findsOneWidget);
    await tester.ensureVisible(question);
    await tester.pumpAndSettle();

    final choices = find.byType(AppAnswerChoices);
    expect(choices, findsOneWidget);
    await revealForTap(tester, choices);

    // Closed frame: the whole segmented box sits inside the viewport.
    final frameRect = tester.getRect(choices);
    expect(withinHorizontally(frameRect, 360), isTrue);

    // «—» (не проверено) is the empty state and is never rendered as a
    // choice; every real choice is fully visible — the old horizontally
    // scrolled SegmentedButton could cut a segment at the viewport edge.
    expect(
      find.descendant(of: choices, matching: find.text('—')),
      findsNothing,
    );
    for (final label in ['тока нет', 'стабильный', 'скачет']) {
      final segment = find.descendant(of: choices, matching: find.text(label));
      expect(segment, findsOneWidget, reason: label);
      final rect = tester.getRect(segment);
      expect(withinHorizontally(rect, 360), isTrue, reason: label);
      expect(frameRect.contains(rect.center), isTrue, reason: label);
    }

    // Selection still commits on release (the tap), as SegmentedButton did.
    await tester.tap(
      find.descendant(of: choices, matching: find.text('скачет')),
    );
    await tester.pumpAndSettle();
    final selectedSemantics = find.descendant(
      of: choices,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.selected == true &&
            (widget.properties.label == 'скачет'),
      ),
    );
    expect(selectedSemantics, findsOneWidget);

    // A repeated tap on the selected choice clears the answer back to the
    // empty state («не замерено»): nothing stays selected.
    await tester.tap(
      find.descendant(of: choices, matching: find.text('скачет')),
    );
    await tester.pumpAndSettle();
    expect(selectedSemantics, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('answer choices fit a wide low (landscape) viewport', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(740, 380));
    await pumpApp(tester);

    final complaintChip = find.text('Не заряжается').first;
    await revealForTap(tester, complaintChip);
    await tester.tap(complaintChip);
    await tester.pumpAndSettle();

    final choices = find.byType(AppAnswerChoices);
    expect(choices, findsOneWidget);
    await revealForTap(tester, choices);

    final frameRect = tester.getRect(choices);
    expect(withinHorizontally(frameRect, 740), isTrue);
    expect(
      find.descendant(of: choices, matching: find.text('—')),
      findsNothing,
    );
    for (final label in ['тока нет', 'стабильный', 'скачет']) {
      final segment = find.descendant(of: choices, matching: find.text(label));
      final rect = tester.getRect(segment);
      expect(withinHorizontally(rect, 740), isTrue, reason: label);
      expect(frameRect.contains(rect.center), isTrue, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('customization section scrolls in landscape; glass toggles '
      'stay reachable', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(740, 380));
    await pumpApp(tester);

    // 740×380 is the landscape rail (compact, scrollable icons).
    final about = find.byKey(const ValueKey('navigation-about'));
    await tester.ensureVisible(about);
    await tester.pumpAndSettle();
    await tester.tap(about);
    await tester.pumpAndSettle();
    // The glass dialog is gone: the header opens no overlay at all, the mode
    // picker lives inside the «Кастомизация» section.
    expect(find.byIcon(Icons.blur_on), findsNothing);
    expect(find.byType(OverlaySurface), findsNothing);

    await revealForTap(tester, find.text('Кастомизация'));
    await tester.tap(find.text('Кастомизация'));
    await tester.pumpAndSettle();
    expect(find.text('Жидкое стекло'), findsOneWidget);

    // The first mode row is fully on screen, not cut mid-line.
    const surfaceHeight = 380.0;
    final firstRow = find.text('Полное');
    expect(firstRow, findsOneWidget);
    await revealForTap(tester, firstRow);
    final firstRect = tester.getRect(firstRow);
    expect(firstRect.top >= 0 && firstRect.bottom <= surfaceHeight, isTrue);

    // Scrolling reaches the moved accessibility toggles with no dead space
    // blocking them.
    await revealForTap(tester, find.text('Уменьшить прозрачность'));
    final lastRow = find.text('Уменьшить прозрачность');
    expect(lastRow, findsOneWidget);
    final lastRect = tester.getRect(lastRow);
    expect(lastRect.top >= 0 && lastRect.bottom <= surfaceHeight, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('screen list edge fades follow scrolling', (tester) async {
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
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': cases,
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();

    final affordance = find.byType(ScrollAffordance);
    expect(affordance, findsOneWidget);
    final state = tester.state<ScrollAffordanceState>(affordance);

    // At the top: content hides below (fade after), nothing above.
    expect(state.edges.value.hasContentAfter, isTrue);
    expect(state.edges.value.hasContentBefore, isFalse);

    // Scroll into the middle: both fades are on.
    await tester.fling(find.byType(ListView), const Offset(0, -600), 800);
    await tester.pumpAndSettle();
    expect(state.edges.value.hasContentBefore, isTrue);
    expect(state.edges.value.hasContentAfter, isTrue);

    // Keep scrolling to the very end: the bottom fade disappears.
    for (var i = 0; i < 15 && state.edges.value.hasContentAfter; i++) {
      await tester.fling(find.byType(ListView), const Offset(0, -800), 1000);
      await tester.pumpAndSettle();
    }
    expect(state.edges.value.hasContentAfter, isFalse);
    expect(state.edges.value.hasContentBefore, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow screen bottom padding clears the bottom bar', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    final scrollFinder = find.byKey(const ValueKey('intake-screen-scroll'));
    final padding = tester
        .widget<SingleChildScrollView>(scrollFinder)
        .padding!
        .resolve(TextDirection.ltr);
    final mediaBottom = MediaQuery.paddingOf(tester.element(scrollFinder))
        .bottom;

    // With `extendBody` the Scaffold reports the floating bar including the
    // system safe area as the body's bottom padding; the screen content adds
    // the shared peek room on top. The old constant was 112 px regardless of
    // the real bar height or gesture area.
    expect(mediaBottom, greaterThanOrEqualTo(GlassTokens.barTotalHeight));
    expect(padding.bottom, mediaBottom + AppTokens.space4);
    expect(padding.bottom, greaterThan(GlassTokens.barHeight));
  });
}
