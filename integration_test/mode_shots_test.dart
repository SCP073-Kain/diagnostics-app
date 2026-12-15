import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Captures the intake screen in every glass mode x theme (narrow layout) —
/// the canonical before/after set for the visual regression table.
///
/// The macOS runner is sandboxed: PNGs land in the app container temp
/// directory (`mode-shots/`) and are copied out by the caller from the
/// `MODE-SHOTS DIR` line of the drive log.
///
/// ```sh
/// flutter drive -d macos --driver=test_driver/perf_driver.dart \
///   --target=integration_test/mode_shots_test.dart
/// # cp <MODE-SHOTS DIR>/*.png docs/regression/current/…
/// ```
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture per-mode screenshots', (tester) async {
    final dataset = await DiagnosticDataset.load();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('updater.autoCheck', false);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final boundaryKey = GlobalKey();
    final output = Directory(
      '${Directory.systemTemp.path}/mode-shots',
    )..createSync(recursive: true);
    debugPrint('MODE-SHOTS DIR ${output.absolute.path}');

    Future<void> shoot(String name) async {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${output.path}/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      debugPrint('MODE-SHOT $name');
    }

    for (final mode in ['full', 'simplified', 'frosted', 'off']) {
      for (final dark in [false, true]) {
        final theme = dark ? 'dark' : 'light';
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
                  width: 390,
                  height: 844,
                  child: DiagnosticApp(
                    key: ValueKey('mode-$mode-$theme'),
                    dataset: dataset,
                  ),
                ),
              ),
            ),
          ),
        );
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (find
              .byKey(const ValueKey('intake-screen-scroll'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        // Let the launch intro (1.3 s) finish so no shot catches its fade.
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump(const Duration(milliseconds: 600));
        await shoot('mode-$mode-$theme-narrow');
      }
    }

    final written = output
        .listSync()
        .whereType<File>()
        .map((file) => file.path)
        .toList();
    binding.reportData = {'screenshots': written};
    debugPrint('MODE-SHOTS ${written.length}');
    expect(written.length, 8);
  });
}
