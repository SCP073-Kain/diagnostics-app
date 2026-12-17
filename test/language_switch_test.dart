import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/dataset_text.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The language switcher must apply immediately and survive a restart.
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
    // The launch intro would cover the UI for the fixed frame counts the
    // tests pump; these tests exercise the screens themselves.
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  /// Loads the English dataset table outside the fake-async zone.
  ///
  /// `rootBundle.loadString` never completes inside `testWidgets`, so the app's
  /// own async load is preloaded here instead.
  Future<void> preload(WidgetTester tester) async {
    await tester.runAsync(() => DatasetText.loadEnglish());
  }

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('switching the language applies without a restart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    // Russian is the system language, so the first launch is Russian.
    expect(find.text('Приёмка'), findsWidgets);
    expect(find.text('Журнал'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('navigation-about')));
    await settle(tester);

    expect(find.text('Язык'), findsOneWidget);
    // The language block is a collapsible section shell now: expand it
    // before reaching the switcher.
    await tester.tap(find.text('Язык'));
    await settle(tester);
    await tester.tap(find.text('English'));
    await settle(tester);

    // The same widget tree now renders English: no restart happened.
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('About'), findsWidgets);
    expect(find.text('Intake'), findsWidgets);
    expect(find.text('Приёмка'), findsNothing);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('app.language'), 'english');

    // Dataset content follows as well: the complaint chips are translated.
    await tester.tap(find.byKey(const ValueKey('navigation-intake')));
    await settle(tester);
    expect(find.text('Not charging'), findsOneWidget);
    expect(find.text('Не заряжается'), findsNothing);

    // And back again, still without a restart. The section keeps its
    // expanded state in the app State, so the switcher is reachable at once.
    await tester.tap(find.byKey(const ValueKey('navigation-about')));
    await settle(tester);
    await tester.tap(find.text('Русский'));
    await settle(tester);
    expect(find.text('Язык'), findsOneWidget);
    expect(find.text('О тестере'), findsWidgets);
  });

  testWidgets('a saved language is restored on launch', (tester) async {
    SharedPreferences.setMockInitialValues({'app.language': 'english'});
    await tester.binding.setSurfaceSize(const Size(1024, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    expect(find.text('Intake'), findsWidgets);
    expect(find.text('Приёмка'), findsNothing);
  });

  testWidgets('a non-Russian system language starts in English', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.platformDispatcher.localesTestValue = const [
      Locale('de', 'DE'),
    ];
    addTearDown(
      () => tester.binding.platformDispatcher.localesTestValue = const [
        Locale('ru'),
      ],
    );
    await tester.binding.setSurfaceSize(const Size(1024, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    expect(find.text('Intake'), findsWidgets);
    expect(find.text('Приёмка'), findsNothing);
  });
}
