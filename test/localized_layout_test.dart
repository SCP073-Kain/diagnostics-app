import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/dataset_text.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// English strings are longer than the Russian ones, and the app must still
/// fit a narrow phone and a large accessibility font without overflowing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue = const [
      Locale('en'),
    ];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.clearLocalesTestValue();
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearTextScaleFactorTestValue();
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

  /// Pumps frames until the entrance animations finish.
  ///
  /// The English table is preloaded once with [preload] *before* pumping:
  /// `runAsync` must not run while frames are in flight.
  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> preload(WidgetTester tester) async {
    await tester.runAsync(() => DatasetText.loadEnglish());
  }

  testWidgets('English fits a 320 px phone at 1.5x text scale', (tester) async {
    SharedPreferences.setMockInitialValues({'app.language': 'english'});
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .textScaleFactorTestValue = 1.5;
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    // An overflow would have been reported as an exception by the framework.
    expect(tester.takeException(), isNull);
    expect(find.text('Intake'), findsWidgets);

    // Walk every tab: the journal and statistics have the densest headers.
    for (final tab in ['Journal', 'Statistics', 'About']) {
      final label = find.descendant(
        of: find.byType(AppBottomNavigationBar),
        matching: find.text(tab),
      );
      if (label.evaluate().isEmpty) continue;
      await tester.tap(label.first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.takeException(),
        isNull,
        reason: 'overflow on the $tab tab at 1.5x text',
      );
    }
  });

  testWidgets('the glass settings sheet fits the same narrow screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app.language': 'english'});
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .textScaleFactorTestValue = 1.5;
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    await tester.tap(find.byIcon(Icons.blur_on));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    // Mode names and the load line are the longest strings in this sheet.
    expect(find.text('Simplified'), findsWidgets);
  });

  testWidgets('navigation items expose semantic labels', (tester) async {
    SharedPreferences.setMockInitialValues({'app.language': 'english'});
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await preload(tester);
    await tester.pumpWidget(app());
    await settle(tester);

    // Assert the semantics our own widgets declare: the destination label, the
    // button role and the selected state, rather than the merged platform tree.
    final nodes = tester
        .widgetList<Semantics>(
          find.descendant(
            of: find.byType(AppBottomNavigationBar),
            matching: find.byType(Semantics),
          ),
        )
        .map((widget) => widget.properties)
        .where((properties) => properties.label != null)
        .toList();
    final labels = nodes.map((properties) => properties.label!).toList();
    expect(labels, containsAll(['Intake', 'Journal', 'Statistics', 'About']));
    expect(nodes.every((properties) => properties.button == true), isTrue);
    expect(nodes.where((properties) => properties.selected == true), hasLength(1));
  });
}
