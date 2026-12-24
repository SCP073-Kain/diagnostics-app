import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/services/updater/update_bootstrap.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Единая закреплённая шапка «Диагностика»: не уезжает при скролле,
/// подзаголовок следует за вкладкой, геометрия и безопасные отступы
/// одинаковы в портрете и на широких окнах, «off» остаётся непрозрачным.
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

  Widget app() {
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

  testWidgets('header stays pinned while the list scrolls', (tester) async {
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

    await tester.fling(find.byType(ListView), const Offset(0, -600), 800);
    await tester.pumpAndSettle();
    expect(headerKey, findsOneWidget);
    expect(tester.getRect(headerKey), atRest);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, greaterThan(0));

    // Scrolling back up never needs to re-mount the header: it never left.
    await tester.fling(find.byType(ListView), const Offset(0, 600), 800);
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

    expect(
      find.descendant(of: headerKey, matching: find.text('0 / 8')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: headerKey, matching: find.text('Всего случаев: 0')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('bottom-nav-statistics')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: headerKey, matching: find.text('Сценариев: 14')),
      findsOneWidget,
    );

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

  testWidgets('shows the system-reported app version in the header and '
      'overview card', (tester) async {
    const channel = MethodChannel('app.updater/installer');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      UpdateBootstrap.isAndroidOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'installedVersion') {
        return {'name': '2.4.3-beta.7', 'code': 37};
      }
      return null;
    });
    UpdateBootstrap.isAndroidOverride = true;
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
    await tester.pumpAndSettle();

    const expected = 'Версия приложения: 2.4.3-beta.7';
    expect(
      find.descendant(of: headerKey, matching: find.text(expected)),
      findsOneWidget,
    );
    final overviewCard = find.byKey(const ValueKey('entrance-about-overview'));
    expect(overviewCard, findsOneWidget);
    expect(
      find.descendant(
        of: overviewCard,
        matching: find.text('Версия приложения: 2.4.3-beta.7'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('1.0.0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('content starts below the pinned header row', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await pumpApp(tester);

    final scrollFinder = find.byKey(const ValueKey('intake-screen-scroll'));
    final padding = tester
        .widget<SingleChildScrollView>(scrollFinder)
        .padding!
        .resolve(TextDirection.ltr);
    expect(padding.top, AppTokens.space4);

    final headerRect = tester.getRect(headerKey);
    final firstSection = tester.getRect(find.byType(AppSection).first);
    expect(firstSection.top, greaterThanOrEqualTo(headerRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide desktop keeps the header capsule and permanent sidebar', (
    tester,
  ) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await pumpApp(tester);

    expect(headerKey, findsOneWidget);
    // R2: the hamburger lives only in the bottom-bar shell; the desktop
    // sidebar folds by width, so the desktop header has no menu button.
    expect(find.byKey(const ValueKey('header-menu')), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-expanded')), findsOneWidget);
    expect(
      find.descendant(of: headerKey, matching: find.text('0 / 8')),
      findsOneWidget,
    );
    final headerRect = tester.getRect(headerKey);
    final sidebarRect = tester.getRect(find.byType(GlassSidebar));
    expect(headerRect.left, greaterThan(sidebarRect.right));
    expect(headerRect.right, greaterThan(1280 - 100));

    final destinations = tester.widgetList<GlassSidebarDestination>(
      find.byType(GlassSidebarDestination),
    );
    expect(destinations, hasLength(5));
    expect(destinations.every((destination) => !destination.compact), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('off mode renders an opaque capsule with the same geometry', (
    tester,
  ) async {
    await seedPreferences({'diag_liquid_glass_mode_v1': 'off'});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await pumpApp(tester);

    expect(headerKey, findsOneWidget);
    final rect = tester.getRect(headerKey);
    expect(rect.height, AppDimens.headerCapsuleHeight);
    expect(rect.top, AppDimens.headerCapsuleTopGap);
    expect(
      find.descendant(of: headerKey, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    tester.takeException();
  });
}
