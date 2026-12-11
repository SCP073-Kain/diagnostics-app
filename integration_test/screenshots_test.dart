import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders the app at fixed window sizes and writes PNG screenshots.
///
/// Run on macOS with:
///
/// ```sh
/// flutter drive -d macos --driver=test_driver/perf_driver.dart \
///   --target=integration_test/screenshots_test.dart
/// ```
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture app screenshots', (tester) async {
    final dataset = await DiagnosticDataset.load();
    final preferences = await SharedPreferences.getInstance();
    final boundaryKey = GlobalKey();
    // The macOS runner is sandboxed, so screenshots go to the app container
    // temporary directory and are copied out by the caller.
    final output = Directory(
      '${Directory.systemTemp.path}/intake-screenshots',
    )..createSync(recursive: true);
    debugPrint('SCREENSHOT DIR ${output.absolute.path}');

    Future<void> shoot(String name) async {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '${output.path}/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      debugPrint('SCREENSHOT $name');
    }

    Future<void> show({
      required Size size,
      required bool dark,
      required String id,
      String mode = 'full',
    }) async {
      await preferences.setBool('diag_theme_v6', dark);
      await preferences.setString('diag_liquid_glass_mode_v1', mode);
      await tester.pumpWidget(
        LiquidGlassWidgets.wrap(
          brightnessResolver: Theme.maybeBrightnessOf,
          theme: const GlassThemeData.ios26(),
          child: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: DiagnosticApp(key: ValueKey(id), dataset: dataset),
              ),
            ),
          ),
        ),
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> goTab(String label) async {
      final sidebar = find.byKey(ValueKey('navigation-$label'));
      final bottom = find.byKey(ValueKey('bottom-nav-$label'));
      // The package GlassTabBar has no keys, so fall back to its label.
      final inBar = find.descendant(
        of: find.byType(AppBottomNavigationBar),
        matching: find.text(label),
      );
      final target = sidebar.evaluate().isNotEmpty
          ? sidebar
          : bottom.evaluate().isNotEmpty
          ? bottom
          : inBar.first;
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 700));
    }

    const wide = Size(1280, 900);
    const narrow = Size(390, 844);

    // Intake: light/dark, wide/narrow.
    await show(size: wide, dark: false, id: 'intake-light-wide');
    await shoot('01-intake-light-wide');
    await show(size: wide, dark: true, id: 'intake-dark-wide');
    await shoot('02-intake-dark-wide');
    await show(size: narrow, dark: false, id: 'intake-light-narrow');
    await shoot('03-intake-light-narrow');
    await show(size: narrow, dark: true, id: 'intake-dark-narrow');
    await shoot('04-intake-dark-narrow');

    // Journal.
    await show(size: wide, dark: false, id: 'journal-light-wide');
    await goTab('Журнал');
    await shoot('05-journal-light-wide');
    await show(size: wide, dark: true, id: 'journal-dark-wide');
    await goTab('Журнал');
    await shoot('06-journal-dark-wide');

    // Statistics.
    await show(size: wide, dark: false, id: 'stats-light-wide');
    await goTab('Статистика');
    await shoot('07-stats-light-wide');
    await show(size: narrow, dark: true, id: 'stats-dark-narrow');
    await goTab('Статистика');
    await shoot('08-stats-dark-narrow');

    // Complete act text inside an expanded journal card.
    await show(size: wide, dark: false, id: 'act-example');
    await goTab('Журнал');
    final panels = find.byType(AppExpandablePanel);
    if (panels.evaluate().isNotEmpty) {
      await tester.ensureVisible(panels.first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(panels.first);
      await tester.pump(const Duration(milliseconds: 900));
    }
    await shoot('09-act-example-wide');

    // Every glass mode on the intake screen, for the regression comparison.
    for (final mode in ['full', 'simplified', 'frosted', 'off']) {
      await show(size: narrow, dark: false, mode: mode, id: 'mode-$mode-l');
      await shoot('mode-$mode-light-narrow');
      await show(size: narrow, dark: true, mode: mode, id: 'mode-$mode-d');
      await shoot('mode-$mode-dark-narrow');
    }

    // Glass settings sheet with the effective quality line.
    final glassButton = find.byIcon(Icons.blur_on);
    if (glassButton.evaluate().isNotEmpty) {
      await tester.tap(glassButton.first);
      await tester.pump(const Duration(milliseconds: 900));
      await shoot('10-glass-settings-wide');
      final close = find.text('Закрыть');
      if (close.evaluate().isNotEmpty) {
        await tester.tap(close.last);
        await tester.pump(const Duration(milliseconds: 600));
      }
    }

    final written = output
        .listSync()
        .whereType<File>()
        .map((file) => file.path)
        .toList();
    binding.reportData = {'screenshots': written};
    debugPrint('SCREENSHOTS ${written.length}');
    expect(written, isNotEmpty);
  });
}
