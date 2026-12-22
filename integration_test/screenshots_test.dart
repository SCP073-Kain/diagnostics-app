import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/services/device/adb_source.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:phone_intake_flutter/widgets/device_section.dart'
    show DeviceSectionScope;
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
    // The macOS runner launches the app without bringing its window to the
    // front («Failed to foreground app»): the engine reports
    // AppLifecycleState.hidden, the framework sets `framesEnabled = false`
    // and every `tester.pump(duration)` waits for a frame that will never be
    // produced — `flutter drive` hangs. Screenshots are rasterized from the
    // RepaintBoundary, not read from the screen, so the test keeps frames
    // enabled for its duration (see [_KeepFramesObserver]).
    final keepFrames = _KeepFramesObserver(binding);
    WidgetsBinding.instance.addObserver(keepFrames);
    addTearDown(() => WidgetsBinding.instance.removeObserver(keepFrames));
    keepFrames.ensureFrames();

    final dataset = await DiagnosticDataset.load();
    final preferences = await SharedPreferences.getInstance();
    // Screenshots must not be covered by a real "update available" dialog:
    // the test build has no APP_VERSION and would see every published release
    // as newer.
    await preferences.setBool('updater.autoCheck', false);
    // The test binding forces an 800x600 surface, which is below the sidebar
    // breakpoint; pin the desktop window size instead.
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    final boundaryKey = GlobalKey();
    // The macOS runner is sandboxed, so screenshots go to the app container
    // temporary directory and are copied out by the caller.
    final output = Directory('${Directory.systemTemp.path}/intake-screenshots')
      ..createSync(recursive: true);
    debugPrint('SCREENSHOT DIR ${output.absolute.path}');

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
      debugPrint('SCREENSHOT $name');
    }

    // Every scenario runs under an explicit wall-clock deadline. In the live
    // binding `tester.pump(duration)` waits for an engine frame, so a window
    // that stops producing frames (or a platform call that never returns)
    // would otherwise keep `flutter drive` waiting forever instead of failing
    // the run with a readable error.
    Future<void> scenario(
      String name,
      Future<void> Function() body, {
      Duration limit = const Duration(seconds: 45),
    }) async {
      final watch = Stopwatch()..start();
      await body().timeout(
        limit,
        onTimeout: () => fail(
          'SCENARIO TIMEOUT: «$name» did not finish within '
          '${limit.inSeconds}s',
        ),
      );
      debugPrint('SCENARIO $name ${watch.elapsedMilliseconds} ms');
    }

    Future<void> show({
      required Size size,
      required bool dark,
      required String id,
      String mode = 'full',
      double textScale = 1,
    }) async {
      await preferences.setBool('diag_theme_v6', dark);
      // The authoritative key: once DataSchema has migrated a store, the
      // legacy v6 boolean above is ignored and the app follows the theme
      // mode — without this line every "light" shot renders system dark.
      await preferences.setString(
        'diag_theme_mode_v7',
        dark ? 'dark' : 'light',
      );
      await preferences.setString('diag_liquid_glass_mode_v1', mode);
      // The app reopens the last visited section (diag_section_v1); every
      // shot must start from the section its id names, so drop the stored
      // choice before pumping a fresh app.
      await preferences.remove('diag_section_v1');
      await tester.pumpWidget(
        LiquidGlassWidgets.wrap(
          brightnessResolver: Theme.maybeBrightnessOf,
          theme: const GlassThemeData.ios26(),
          child: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: DiagnosticApp(key: ValueKey(id), dataset: dataset),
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
      // The launch intro runs 1.3 s on top of the starting UI; let it finish
      // so no shot catches its fade-out.
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> goTab(String label) async {
      final sidebar = find.byKey(ValueKey('navigation-$label'));
      final bottom = find.byKey(ValueKey('bottom-nav-$label'));
      // The navigation items are keyed by stable identifiers, so no localized
      // label is needed here.
      final target = sidebar.evaluate().isNotEmpty ? sidebar : bottom;
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 700));
    }

    // Wide shots are clamped to the desktop window (1200x800 by default).
    const wide = Size(1200, 800);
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
    await goTab('journal');
    await shoot('05-journal-light-wide');
    await show(size: wide, dark: true, id: 'journal-dark-wide');
    await goTab('journal');
    await shoot('06-journal-dark-wide');

    // Statistics.
    await show(size: wide, dark: false, id: 'stats-light-wide');
    await goTab('statistics');
    await shoot('07-stats-light-wide');
    await show(size: narrow, dark: true, id: 'stats-dark-narrow');
    await goTab('statistics');
    await shoot('08-stats-dark-narrow');

    // Device section: narrow layout reaches it through the drawer (the
    // bottom bar keeps its four tabs). Long pumps let the drawer close,
    // the section transition and the header reveal finish before the shot.
    // The screenshot run must not depend on real hardware. Opening the
    // section starts a live DeviceDetector (adb track-devices, usbmuxd,
    // `system_profiler`, `idevice_id -l/-n` every 4 s). A Wi-Fi iPhone that
    // keeps appearing/disappearing makes the captured state random, and a
    // poll or trust probe still in flight when the next `show()` disposes
    // the app resumes on the disposed detector (`notifyListeners` after
    // `dispose`) and fails the run. DiagnosticApp has no injection seam, so
    // the test reaches the detector it already mounted through the widget
    // tree (DeviceSectionScope.detector), stops it, lets whatever was in
    // flight land while the app is still alive, and seeds a deterministic
    // fake Android device with the detector's own test hook. No real
    // channel is consulted afterwards.
    await scenario(
      'device-light-narrow',
      () async {
        await show(size: narrow, dark: false, id: 'device-light-narrow');
        await tester.tap(find.byKey(const ValueKey('header-menu')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.byKey(const ValueKey('drawer-device')));
        await tester.pump(const Duration(milliseconds: 1500));

        final detector = tester
            .widget<DeviceSectionScope>(find.byType(DeviceSectionScope))
            .detector;
        // No lockdown probes after the stop; the default probe would spawn
        // `ideviceinfo` for a real network iPhone.
        detector.setTrustProbe(null);
        // Cancels the 4 s timer and closes the adb/usbmuxd sockets.
        await detector.stop();
        // A poll that had already started (the first one runs inside
        // `start()`) finishes asynchronously and may still emit a snapshot;
        // wait it out before pinning the fake device list.
        await tester.pump(const Duration(seconds: 10));
        detector.rebuildForTest(
          adb: const [AdbDeviceLine(serial: 'RF8N20ABCD', state: 'device')],
        );
        await tester.pump(const Duration(milliseconds: 500));
        await shoot('12-device-light-narrow');
      },
      limit: const Duration(seconds: 45),
    );

    // Complete act text inside an expanded journal card.
    await show(size: wide, dark: false, id: 'act-example');
    await goTab('journal');
    final panels = find.byType(AppExpandablePanel);
    if (panels.evaluate().isNotEmpty) {
      await tester.ensureVisible(panels.first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(panels.first);
      await tester.pump(const Duration(milliseconds: 900));
    }
    await shoot('09-act-example-wide');

    // About screen and the intake form at 200% text (accessibility check).
    await show(size: wide, dark: false, id: 'about-light-wide');
    await goTab('about');
    await shoot('11-about-light-wide');
    await show(size: narrow, dark: true, id: 'about-dark-narrow');
    await goTab('about');
    await shoot('12-about-dark-narrow');
    await show(size: narrow, dark: false, id: 'intake-scale2', textScale: 2);
    await shoot('13-intake-light-narrow-scale2');

    // Every glass mode on the intake screen, for the regression comparison.
    for (final mode in ['full', 'simplified', 'frosted', 'off']) {
      await show(size: narrow, dark: false, mode: mode, id: 'mode-$mode-l');
      await shoot('mode-$mode-light-narrow');
      await show(size: narrow, dark: true, mode: mode, id: 'mode-$mode-d');
      await shoot('mode-$mode-dark-narrow');
    }

    // «Кастомизация» section with the in-section glass picker (the glass
    // settings dialog was removed).
    await show(size: wide, dark: false, id: 'customization-light-wide');
    await goTab('about');
    await tester.ensureVisible(find.text('Кастомизация'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Кастомизация'));
    await tester.pump(const Duration(milliseconds: 700));
    await shoot('10-customization-expanded-wide');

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

/// Keeps the live test binding's frame gate open while the screenshot run
/// needs frames: see the call site in `main`.
///
/// Only the gate is reset (`resetInternalState` clears the lifecycle state
/// and sets `framesEnabled = true`) instead of injecting a
/// real «resumed» lifecycle event: a resumed event makes the app re-apply
/// the display mode and re-fetch device statistics, which would start a live
/// probe cycle right in the middle of the deterministic device shot.
class _KeepFramesObserver with WidgetsBindingObserver {
  _KeepFramesObserver(this.binding);

  final IntegrationTestWidgetsFlutterBinding binding;

  /// Re-enables frames if the engine reported the window as hidden.
  void ensureFrames() {
    if (binding.framesEnabled) return;
    binding.resetInternalState();
    binding.scheduleFrame();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The binding has already applied `framesEnabled = false` when the
    // observers are notified; re-open the gate right after so the pending
    // pump gets its frame.
    if (binding.framesEnabled) return;
    scheduleMicrotask(ensureFrames);
  }
}
