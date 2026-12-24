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

/// One-off baseline capture for task N-01: the current navigation state at
/// fixed desktop window sizes, both themes, glass mode full.
///
/// NOT part of the regression suite — the file is untracked and must not be
/// committed. Output goes to the app-container temp dir `n01-baseline/` and
/// is copied out by the caller (see artifacts/N-01/README.md).
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('N-01 baseline screenshots', (tester) async {
    final dataset = await DiagnosticDataset.load();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('updater.autoCheck', false);
    await preferences.setBool('diag_theme_v6', false);
    await preferences.setString('diag_theme_mode_v7', 'light');
    await preferences.setString('diag_liquid_glass_mode_v1', 'full');
    final boundaryKey = GlobalKey();
    final output = Directory('${Directory.systemTemp.path}/n01-baseline')
      ..createSync(recursive: true);
    debugPrint('N01 DIR ${output.absolute.path}');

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
      debugPrint('N01 SHOT $name');
    }

    const sizes = [
      ('800x600', Size(800, 600)),
      ('1280x800', Size(1280, 800)),
      ('1920x1080', Size(1920, 1080)),
    ];
    final written = <String>[];
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';
      await preferences.setBool('diag_theme_v6', dark);
      await preferences.setString('diag_theme_mode_v7', dark ? 'dark' : 'light');
      await preferences.setString('diag_liquid_glass_mode_v1', 'full');
      for (final (label, size) in sizes) {
        await tester.binding.setSurfaceSize(size);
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
                  child: DiagnosticApp(
                    key: ValueKey('n01-$theme-$label'),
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
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pump(const Duration(milliseconds: 600));
        final name = 'desktop-$label-$theme';
        await shoot(name);
        written.add(name);
      }
    }

    binding.reportData = {'screenshots': written};
    expect(written.length, 6);
  });
}
