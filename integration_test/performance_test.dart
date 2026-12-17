import 'dart:convert';
import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/main.dart' as app;
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/models/intake_case.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/app_motion.dart';
import 'package:phone_intake_flutter/widgets/overlays/overlay_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _storeKey = 'diag_tester_v5';
const String _themeKey = 'diag_theme_v6';
const String _glassModeKey = 'diag_liquid_glass_mode_v1';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('intake app performance profile', (tester) async {
    final dataset = await DiagnosticDataset.load();
    final seeded = _buildSeedCases(dataset);

    final preferences = await SharedPreferences.getInstance();
    await preferences.clear();
    // This build has no APP_VERSION, so the updater would offer 1.1.5 over it
    // and the dialog barrier would swallow the scenario taps.
    await preferences.setBool('updater.autoCheck', false);
    await preferences.setString(
      _storeKey,
      jsonEncode({
        'v': 7,
        'cases': seeded.map((item) => item.toJson()).toList(),
        'draft': IntakeCase().toJson(),
        'lastExport': null,
      }),
    );
    // GLASS_MODE lets one run measure a single mode, so the report can be
    // compared mode by mode: --dart-define=GLASS_MODE=frosted
    const glassMode = String.fromEnvironment(
      'GLASS_MODE',
      defaultValue: 'full',
    );
    await preferences.setString(_glassModeKey, glassMode);
    await preferences.remove(_themeKey);

    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> values) => timings.addAll(values);
    binding.addTimingsCallback(collect);
    addTearDown(() => binding.removeTimingsCallback(collect));

    await app.main();
    await _waitForApp(tester);

    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    final phases = <Map<String, Object?>>[];

    Future<void> measure(
      String name,
      Future<void> Function() action,
    ) async {
      // FrameTiming is delivered in batches once per second; flush the old
      // batch before the measured action starts.
      await Future<void>.delayed(const Duration(seconds: 2));
      timings.clear();
      await action();
      await Future<void>.delayed(const Duration(seconds: 2));
      final snapshot = List<FrameTiming>.of(timings);
      timings.clear();
      phases.add(_summarize(name, snapshot));
      debugPrint('PERF_PHASE ${jsonEncode(phases.last)}');
    }

    await measure('journal', () async {
      await _tapNavigation(tester, 'journal');
      await _settle(tester);
      final list = find.byType(ListView).first;
      await tester.drag(list, const Offset(0, -420));
      await _settle(tester);
      final panels = find.byType(AppExpandablePanel);
      if (panels.evaluate().isNotEmpty) {
        await tester.tap(panels.first);
        await _settle(tester);
      }
      await tester.drag(list, const Offset(0, 320));
      await _settle(tester);
      await tester.drag(list, const Offset(0, -320));
      await _settle(tester);
    });

    // Sheet drag-to-dismiss: open the journal actions sheet, drag it down
    // so the spring carries it off-screen, then reopen and drag back up to
    // exercise the rubber-band settle.
    await measure('sheet_drag', () async {
      await _tapNavigation(tester, 'journal');
      await _settle(tester);
      final menu = find.byIcon(Icons.more_vert).first;
      // The journal header scrolls with the list; bring it back on screen.
      await tester.ensureVisible(menu);
      await _settle(tester);

      Future<bool> openSheet() async {
        await tester.tap(menu, warnIfMissed: false);
        await _settle(tester, 500);
        return find.byType(OverlaySurface).evaluate().isNotEmpty;
      }

      if (!await openSheet()) return;
      // Drag from the sheet's top edge: the content area belongs to the
      // inner list, the chrome belongs to the sheet.
      Future<void> dragSheet(double dy) async {
        final rect = tester.getRect(find.byType(OverlaySurface).first);
        final gesture = await tester.startGesture(
          rect.topCenter + const Offset(0, 16),
        );
        await gesture.moveBy(Offset(0, dy));
        await gesture.up();
      }

      await dragSheet(480);
      await _settle(tester, 1500);
      if (find.byType(OverlaySurface).evaluate().isNotEmpty) {
        debugPrint('PERF_DEBUG dismiss drag did not close the sheet');
        await tester.tapAt(const Offset(20, 100));
        await _settle(tester, 500);
      }
      await tester.ensureVisible(menu);
      await _settle(tester);
      if (!await openSheet()) return;
      // Rubber-band: an upward pull meets resistance and settles back.
      await dragSheet(-60);
      await _settle(tester, 1200);
      // Close the sheet through the barrier so the phase ends clean.
      await tester.tapAt(const Offset(20, 100));
      await _settle(tester);
    });

    // Bottom navigation drag: the indicator follows the finger 1:1 and the
    // release hands the velocity into the settle spring.
    await measure('navbar_drag', () async {
      await tester.drag(find.byType(AppBottomNavigationBar), const Offset(160, 0));
      await _settle(tester);
      await tester.drag(find.byType(AppBottomNavigationBar), const Offset(-160, 0));
      await _settle(tester);
      await tester.drag(find.byType(AppBottomNavigationBar), const Offset(80, 0));
      await _settle(tester);
    });

    await measure('statistics', () async {
      await _tapNavigation(tester, 'statistics');
      await _settle(tester);
      final list = find.byType(ListView).first;
      await tester.drag(list, const Offset(0, -360));
      await _settle(tester);
      final panels = find.byType(AppExpandablePanel);
      if (panels.evaluate().isNotEmpty) {
        await tester.tap(panels.first);
        await _settle(tester);
      }
      await tester.drag(list, const Offset(0, 260));
      await _settle(tester);
    });

    await measure('intake_answers', () async {
      await _tapNavigation(tester, 'intake');
      await _settle(tester);
      // The chip label is localized, so pick the first complaint chip by type.
      final complaint = find.byType(AppPillButton).first;
      await tester.ensureVisible(complaint);
      await _settle(tester);
      await tester.tap(complaint);
      await _settle(tester);

      final scenario = dataset.scenarios['Не заряжается']!;
      var tapped = 0;
      for (final question in scenario.questions) {
        if (!question.isBoolean) continue;
        final control = find.byKey(ValueKey('answer-${question.label}'));
        if (control.evaluate().isEmpty) continue;
        await tester.ensureVisible(control);
        await tester.pump(const Duration(milliseconds: 120));
        // Answer chips are localized; take the middle segment (Yes).
        final yes = find.descendant(
          of: control,
          matching: find.byType(Text),
        ).at(1);
        if (yes.evaluate().isEmpty) continue;
        // The glass segmented control can paint the label twice while it
        // animates, so tap the first match.
        await tester.tap(yes.first);
        await tester.pump(const Duration(milliseconds: 240));
        tapped++;
        if (tapped == 8) break;
      }
      await _settle(tester);
    });

    await measure('theme_and_accent', () async {
      await _tapNavigation(tester, 'about');
      await _settle(tester);
      await tester.ensureVisible(find.text('Кастомизация'));
      await _settle(tester);
      await tester.tap(find.text('Кастомизация'));
      await _settle(tester);
      // Theme round-trip through the section switch (the section duplicate
      // and the header button drive the same state).
      await tester.ensureVisible(find.text('Тёмная'));
      await _settle(tester);
      await tester.tap(find.text('Тёмная'));
      await _settle(tester);
      await tester.tap(find.text('Светлая'));
      await _settle(tester);
      // Accent palette round-trip: a live scheme rebuild, same geometry.
      final green = find.byKey(const ValueKey('accent-swatch-green'));
      final fallback = find.byKey(const ValueKey('accent-swatch-default'));
      await tester.ensureVisible(green);
      await _settle(tester);
      await tester.tap(green);
      await _settle(tester);
      await tester.ensureVisible(fallback);
      await _settle(tester);
      await tester.tap(fallback);
      await _settle(tester);
    });

    await measure('tab_switches', () async {
      for (var round = 0; round < 2; round++) {
        for (final label in ['journal', 'statistics', 'about', 'intake']) {
          await _tapNavigation(tester, label);
          await _settle(tester);
        }
      }
    });

    final payload = <String, Object?>{
      'platform': defaultTargetPlatform.name,
      'operatingSystem': defaultTargetPlatform == TargetPlatform.macOS
          ? 'macOS'
          : 'Android',
      'logicalSize': {
        'width': size.width.round(),
        'height': size.height.round(),
      },
      'devicePixelRatio': tester.view.devicePixelRatio,
      'seedCases': seeded.length,
      'glassMode': glassMode,
      'phases': phases,
    };
    binding.reportData = payload;
    debugPrint('PERF_RESULT ${jsonEncode(payload)}');
    expect(phases, isNotEmpty);
  });
}


/// Fixed-frame settle helper.
///
/// `pumpAndSettle` can wait forever on devices where the premium glass
/// shader keeps scheduling frames; pumping a bounded number of frames is
/// deterministic and works the same in debug, profile and release.
Future<void> _settle(WidgetTester tester, [int milliseconds = 800]) async {
  var elapsed = 0;
  while (elapsed < milliseconds) {
    const step = 100;
    await tester.pump(const Duration(milliseconds: step));
    elapsed += step;
  }
}

Future<void> _waitForApp(WidgetTester tester) async {
  for (var attempt = 0; attempt < 80; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byKey(const ValueKey('intake-screen-scroll')).evaluate().isNotEmpty) {
      return;
    }
  }
  fail('The app did not show the intake screen.');
}

Future<void> _tapNavigation(WidgetTester tester, String label) async {
  final sidebar = find.byKey(ValueKey('navigation-$label'));
  final bottom = find.byKey(ValueKey('bottom-nav-$label'));
  final target = sidebar.evaluate().isNotEmpty ? sidebar : bottom;
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(target);
}

List<IntakeCase> _buildSeedCases(DiagnosticDataset dataset) {
  final scenarios = dataset.scenarios.values.toList(growable: false);
  final cases = <IntakeCase>[];
  for (var index = 0; index < 24; index++) {
    final scenario = scenarios[index % scenarios.length];
    final answers = <String, dynamic>{};
    for (var q = 0; q < scenario.questions.length; q++) {
      final question = scenario.questions[q];
      if (question.isBoolean) {
        answers[question.label] = (index + q) % 3 == 0 ? 'нет' : 'да';
      } else if (question.choices.isNotEmpty) {
        answers[question.label] =
            question.choices[(index + q) % question.choices.length];
      } else if (question.isNumeric) {
        answers[question.label] = (index % 5 + 1) * 0.5;
      }
    }
    for (var s = 0; s < dataset.shared.length; s++) {
      if ((index + s) % 4 == 3) continue;
      answers[dataset.shared[s]] = (index + s) % 4 == 0 ? 'да' : 'нет';
    }
    final confirmed =
        index % 3 == 0 && scenario.hypotheses.isNotEmpty
        ? scenario.hypotheses.first.name
        : '';
    cases.add(
      IntakeCase(
        id: 'seed-$index',
        complaint: scenario.name,
        model: dataset.models[index % dataset.models.length],
        date: '2026-11-${(index % 28 + 1).toString().padLeft(2, '0')}',
        answers: answers,
        confirmed: confirmed,
        basis: confirmed.isEmpty ? '' : 'Тестовая запись',
        platform: index.isEven ? 'Android' : 'iOS',
        timestamp: 1700000000000 + index * 1000,
      ),
    );
  }
  return cases;
}

Map<String, Object?> _summarize(String name, List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return {'name': name, 'frames': 0};
  }
  final build = timings.map((item) => _ms(item.buildDuration)).toList();
  final raster = timings.map((item) => _ms(item.rasterDuration)).toList();
  final total = List<double>.generate(
    timings.length,
    (index) => build[index] + raster[index],
  );
  final span = timings.map((item) => _ms(item.totalSpan)).toList();
  return {
    'name': name,
    'frames': timings.length,
    'build': _stats(build),
    'raster': _stats(raster),
    'build_plus_raster': _stats(total),
    'total_span': _stats(span),
    'jank_build_over_16ms': build.where((value) => value > 16.67).length,
    'jank_raster_over_16ms': raster.where((value) => value > 16.67).length,
    'jank_total_over_16ms': total.where((value) => value > 16.67).length,
    'jank_total_over_32ms': total.where((value) => value > 32).length,
  };
}

double _ms(Duration value) => value.inMicroseconds / 1000;

Map<String, Object?> _stats(List<double> values) {
  final sorted = List<double>.of(values)..sort();
  double percentile(double fraction) {
    if (sorted.isEmpty) return 0;
    final index = ((sorted.length - 1) * fraction).round();
    return sorted[index];
  }

  final sum = values.fold<double>(0, (total, value) => total + value);
  return {
    'average': _round(sum / values.length),
    'p50': _round(percentile(0.5)),
    'p90': _round(percentile(0.9)),
    'p99': _round(percentile(0.99)),
    'max': _round(sorted.last),
  };
}

double _round(double value) => (value * 100).round() / 100;
