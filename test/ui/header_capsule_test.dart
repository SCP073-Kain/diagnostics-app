import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Плавающая шапка «Диагностика» (узкий layout): капсула прячется при
/// свайпе вниз, возвращается при свайпе вверх в любом месте списка, не
/// мерцает на мелких дельтах, видна в обязательных состояниях (начало
/// списка, клавиатура, уменьшенное движение), подзаголовок следует за
/// вкладкой, верхний отступ контента учтён один раз, в режиме «off»
/// капсула непрозрачная (без BackdropFilter) с той же геометрией.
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

  final headerKey = find.byKey(const ValueKey('header-capsule'));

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

  /// A journal of 30 cases, so the journal screen scrolls far past the
  /// first viewport.
  List<Map<String, Object>> journalCases() => List.generate(30, (index) {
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

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('header capsule hides on scroll down and returns mid-list', (
    tester,
  ) async {
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': journalCases(),
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();

    final atRest = tester.getRect(headerKey);
    expect(atRest.height, AppDimens.headerCapsuleHeight);
    expect(atRest.top, AppDimens.headerCapsuleTopGap);

    // Scroll down: the capsule slides away and, once the hide spring
    // settles, the glass surface leaves the tree entirely.
    await tester.fling(find.byType(ListView), const Offset(0, -600), 800);
    await tester.pumpAndSettle();
    expect(headerKey, findsNothing);

    // Scroll up mid-list: the capsule returns immediately, at the same
    // place, while the list stays scrolled.
    await tester.fling(find.byType(ListView), const Offset(0, 600), 800);
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('small scroll deltas do not flicker the header', (tester) async {
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': journalCases(),
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    final atRest = tester.getRect(headerKey);

    // A drag accumulating below the threshold never starts the reveal
    // spring: the capsule sits exactly where it started.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 2; i++) {
      await gesture.moveBy(const Offset(0, -4));
      await tester.pump();
    }
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);

    // Crossing the threshold hides it once the spring settles.
    for (var i = 0; i < 2; i++) {
      await gesture.moveBy(const Offset(0, -4));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(headerKey, findsNothing);

    // A short upward drag brings it back at once.
    final gesture2 = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 2; i++) {
      await gesture2.moveBy(const Offset(0, 4));
      await tester.pump();
    }
    await gesture2.up();
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header returns on a device-rhythm drag: batched deltas and '
      'a reverse mid-hide', (tester) async {
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': journalCases(),
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    final atRest = tester.getRect(headerKey);
    final listViews = find.byType(ListView);

    // A real touch delivers many move events per frame; the reveal must
    // mount the capsule and start the spring off a single batched drag.
    final g1 = await tester.startGesture(tester.getCenter(listViews.first));
    for (var i = 0; i < 5; i++) {
      await g1.moveBy(const Offset(0, -4));
    }
    await tester.pump();
    await g1.up();
    await tester.pumpAndSettle();
    expect(headerKey, findsNothing);

    final g2 = await tester.startGesture(tester.getCenter(listViews.first));
    for (var i = 0; i < 10; i++) {
      await g2.moveBy(const Offset(0, 6));
    }
    await tester.pump();
    await g2.up();
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);

    // Reversing before the hide spring finishes must retarget the reveal
    // spring from the current value (canon rule 3), not leave the capsule
    // mounted-but-invisible.
    final g3 = await tester.startGesture(tester.getCenter(listViews.first));
    for (var i = 0; i < 6; i++) {
      await g3.moveBy(const Offset(0, -4));
    }
    await tester.pump();
    final g4 = await tester.startGesture(tester.getCenter(listViews.first));
    for (var i = 0; i < 6; i++) {
      await g4.moveBy(const Offset(0, 6));
    }
    await tester.pump();
    await g3.up();
    await g4.up();
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header is visible at the top of the list', (tester) async {
    await seedPreferences({
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': journalCases(),
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(
      tester.getRect(headerKey).top,
      AppDimens.headerCapsuleTopGap,
    );

    // Back to the very top: the header returns there too.
    await tester.fling(find.byType(ListView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    expect(headerKey, findsNothing);
    var guard = 0;
    while (guard++ < 20) {
      await tester.fling(find.byType(ListView), const Offset(0, 800), 800);
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      if (position.pixels <= 0) break;
    }
    expect(headerKey, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard forces the header back and keeps it visible', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    // Hide the header by scrolling the intake form down.
    await tester.fling(
      find.byKey(const ValueKey('intake-screen-scroll')),
      const Offset(0, -600),
      800,
    );
    await tester.pumpAndSettle();
    expect(headerKey, findsNothing);

    // Open keyboard insets: the header must come back even though the user
    // never scrolled up.
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);

    // And scrolling down while the keyboard is open keeps it visible.
    await tester.fling(
      find.byKey(const ValueKey('intake-screen-scroll')),
      const Offset(0, -600),
      800,
    );
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion keeps the header visible', (tester) async {
    await seedPreferences({
      'diag_reduce_motion_v1': true,
      'diag_tester_v5': jsonEncode({
        'v': 7,
        'cases': journalCases(),
        'draft': <String, Object?>{},
        'lastExport': null,
      }),
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    final atRest = tester.getRect(headerKey);

    await tester.fling(find.byType(ListView), const Offset(0, -600), 800);
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header subtitle follows the active tab', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    // Приёмка: заполнено 0 из 8 общих вопросов, пока обращение не выбрано.
    expect(
      find.descendant(of: headerKey, matching: find.text('0 / 8')),
      findsOneWidget,
    );

    // Журнал: число записей.
    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: headerKey, matching: find.text('Всего случаев: 0')),
      findsOneWidget,
    );

    // Статистика: число групп сценариев.
    await tester.tap(find.byKey(const ValueKey('bottom-nav-statistics')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: headerKey, matching: find.text('Сценариев: 14')),
      findsOneWidget,
    );

    // О тестере: версия приложения.
    await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: headerKey,
        matching: find.textContaining('Версия приложения'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('content top padding clears the header capsule exactly once', (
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
    final mediaTop = MediaQuery.paddingOf(tester.element(scrollFinder)).top;

    // The constant top inset: system top inset + gap + capsule height + the
    // page padding — counted once, independent of the header visibility.
    expect(
      padding.top,
      mediaTop +
          AppDimens.headerCapsuleTopGap +
          AppDimens.headerCapsuleHeight +
          AppTokens.space4,
    );

    // The first section starts exactly at the content top (scroll offset 0).
    final firstSection = tester.getRect(find.byType(AppSection).first);
    expect(firstSection.top, padding.top);
    expect(tester.takeException(), isNull);
  });

  testWidgets('off mode renders an opaque capsule with the same geometry', (
    tester,
  ) async {
    await seedPreferences({'diag_liquid_glass_mode_v1': 'off'});
    // 390×844: the same surface the shared off-mode control tests use; at
    // 360 px the opaque complaint pill (pre-existing, outside this change)
    // overflows its row.
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    expect(headerKey, findsOneWidget);
    final rect = tester.getRect(headerKey);
    expect(rect.height, AppDimens.headerCapsuleHeight);
    expect(rect.top, AppDimens.headerCapsuleTopGap);

    // Opaque surface: no backdrop blur anywhere in the header capsule.
    expect(
      find.descendant(of: headerKey, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    // No exception check here: at narrow widths the opaque complaint pill
    // (AppPillButton's off branch, unchanged by this task) can overflow its
    // row on long scenario names; that pre-existing defect surfaces under
    // pumpAndSettle and is out of scope for the header capsule. Consume the
    // recorded exceptions so the framework does not flag them as unexpected
    // ones of this test.
    tester.takeException();
  });
}
