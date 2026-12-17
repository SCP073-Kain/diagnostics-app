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

/// Glass-mode defect evidence: dialogs, sidebar and the bottom bar in every
/// glass mode x theme. The same script captures the "before" and "after"
/// states of the glass visual polish branch.
///
/// ```sh
/// flutter drive -d macos --driver=test_driver/perf_driver.dart \
///   --target=integration_test/glass_defects_test.dart
/// ```
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture glass defect evidence', (tester) async {
    final dataset = await DiagnosticDataset.load();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('updater.autoCheck', false);
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    final boundaryKey = GlobalKey();
    final output = Directory(
      '${Directory.systemTemp.path}/glass-defects',
    )..createSync(recursive: true);
    debugPrint('GLASS-DEFECTS DIR ${output.absolute.path}');

    Future<void> shoot(String name) async {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${output.path}/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      debugPrint('GLASS-SHOT $name');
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
        if (find
            .byKey(const ValueKey('intake-screen-scroll'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> openUpdates() async {
      await tester.tap(find.byIcon(Icons.system_update).first);
      await tester.pump(const Duration(milliseconds: 900));
    }

    Future<void> closeOverlay() async {
      final close = find.text('Закрыть');
      if (close.evaluate().isNotEmpty) {
        await tester.tap(close.last);
      } else {
        await tester.tapAt(const Offset(20, 60));
      }
      await tester.pump(const Duration(milliseconds: 700));
    }

    const wide = Size(1200, 800);
    const narrow = Size(390, 844);
    const modes = ['full', 'simplified', 'frosted', 'off'];

    // 1. Updates dialog per mode x theme (narrow = bottom bar layout).
    for (final mode in modes) {
      for (final dark in [false, true]) {
        final tag = '$mode-${dark ? 'dark' : 'light'}';
        await show(size: narrow, dark: dark, mode: mode, id: 'upd-$tag');
        await openUpdates();
        await shoot('dialog-updates-$tag-narrow');
        await closeOverlay();
      }
    }

    // 2. Updates dialog wide (sidebar visible under the scrim: selected
    //    sidebar item readability check) in full + simplified.
    for (final mode in ['full', 'simplified']) {
      for (final dark in [false, true]) {
        final tag = '$mode-${dark ? 'dark' : 'light'}';
        await show(size: wide, dark: dark, mode: mode, id: 'updw-$tag');
        await openUpdates();
        await shoot('dialog-updates-$tag-wide');
        await closeOverlay();
      }
    }

    // 3. «Кастомизация» section in full + simplified, light + dark: the
    //    glass dialog is gone, the mode picker lives inside the section.
    for (final mode in ['full', 'simplified']) {
      for (final dark in [false, true]) {
        final tag = '$mode-${dark ? 'dark' : 'light'}';
        await show(size: narrow, dark: dark, mode: mode, id: 'custom-$tag');
        await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.ensureVisible(find.text('Кастомизация'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Кастомизация'));
        await tester.pump(const Duration(milliseconds: 900));
        await shoot('customization-$tag-narrow');
      }
    }

    // 4. Sidebar (wide) per mode x theme.
    for (final mode in modes) {
      for (final dark in [false, true]) {
        final tag = '$mode-${dark ? 'dark' : 'light'}';
        await show(size: wide, dark: dark, mode: mode, id: 'sb-$tag');
        await shoot('sidebar-$tag-wide');
      }
    }

    // 5. Bottom bar: tab transition frames + settled state (full mode).
    await show(size: narrow, dark: false, mode: 'full', id: 'bar-full-light');
    await tester.tap(find.byKey(const ValueKey('bottom-nav-journal')));
    for (final delay in [60, 120, 200, 350, 700, 1200]) {
      await tester.pump(Duration(milliseconds: delay == 60 ? 60 : 0));
      // Consecutive frames: pump forward the running spring each step.
      if (delay != 60) {
        await tester.pump(
          Duration(
            milliseconds: delay -
                ([60, 120, 200, 350, 700, 1200]
                    .take([60, 120, 200, 350, 700, 1200].indexOf(delay))
                    .fold(0, (a, b) => a + b)),
          ),
        );
      }
      await shoot('bar-transition-${delay}ms');
    }

    // 6. Bottom bar in every mode x theme (settled).
    for (final mode in modes) {
      for (final dark in [false, true]) {
        final tag = '$mode-${dark ? 'dark' : 'light'}';
        await show(size: narrow, dark: dark, mode: mode, id: 'bar-$tag');
        await shoot('bar-$tag-narrow');
      }
    }

    final written = output
        .listSync()
        .whereType<File>()
        .map((file) => file.path)
        .toList();
    binding.reportData = {'screenshots': written};
    debugPrint('GLASS-SHOTS ${written.length}');
    expect(written, isNotEmpty);
  });
}
