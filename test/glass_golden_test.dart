import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';

/// Golden coverage for the glass controls in every mode.
///
/// Baselines live in `test/goldens/` and are **only** generated on an approved
/// visual state:
///
/// ```sh
/// flutter test test/glass_golden_test.dart --update-goldens
/// ```
///
/// Until a baseline exists the matching test is skipped, so the suite stays
/// green without silently inventing reference images.
void main() {
  const goldensDir = 'test/goldens';

  bool hasGolden(String name) =>
      File('$goldensDir/$name.png').existsSync();

  // Baselines are rasterized by the host engine, so they are only comparable
  // on the machine that generated them. The build machine is macOS; CI runs
  // Linux, where these would fail for font reasons rather than UI reasons.
  final goldensSupported = Platform.isMacOS;

  /// Skips a golden that has no baseline yet, unless baselines are being
  /// generated right now (`--update-goldens`).
  bool skipGolden(String name) =>
      !goldensSupported || (!autoUpdateGoldenFiles && !hasGolden(name));

  Widget wrap(Widget child, {bool dark = false}) => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: LocaleController.supportedLocales,
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 380, child: child),
        ),
      ),
    ),
  );

  for (final mode in LiquidGlassMode.values) {
    final quality = LiquidGlassTheme.maxQuality(
      mode,
      TargetPlatform.macOS,
    );

    testWidgets(
      'bottom bar matches golden — ${mode.name}',
      skip: skipGolden('bottom-bar-${mode.name}'),
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(420, 160));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          wrap(
            AppBottomNavigationBar(
              selectedIndex: 1,
              onSelected: (_) {},
              mode: mode,
              quality: quality,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await expectLater(
          find.byType(AppBottomNavigationBar),
          matchesGoldenFile('goldens/bottom-bar-${mode.name}.png'),
        );
      },
    );

    testWidgets(
      'chips match golden — ${mode.name}',
      skip: skipGolden('chips-${mode.name}'),
      (tester) async {
        await tester.pumpWidget(
          wrap(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppPillButton(
                  label: 'Не заряжается',
                  leading: const Text('🔌'),
                  selected: true,
                  mode: mode,
                  quality: quality,
                  onPressed: () {},
                ),
                AppPillButton(
                  label: 'Не включается',
                  leading: const Text('⏻'),
                  mode: mode,
                  quality: quality,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await expectLater(
          find.byType(Wrap),
          matchesGoldenFile('goldens/chips-${mode.name}.png'),
        );
      },
    );

    testWidgets(
      'segments match golden — ${mode.name}',
      skip: skipGolden('segments-${mode.name}'),
      (tester) async {
        await tester.pumpWidget(
          wrap(
            AppSegmentedControl(
              options: const ['—', 'да', 'нет'],
              selectedIndex: 1,
              selectedValue: 'да',
              mode: mode,
              quality: quality,
              onSelected: (_) {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await expectLater(
          find.byType(AppSegmentedControl),
          matchesGoldenFile('goldens/segments-${mode.name}.png'),
        );
      },
    );

    testWidgets(
      'control heights are equal in every mode — ${mode.name}',
      (tester) async {
        // Cheap invariant that never needs a baseline: geometry must not
        // depend on the glass mode.
        await tester.pumpWidget(
          wrap(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSegmentedControl(
                  options: const ['—', 'да', 'нет'],
                  selectedIndex: 1,
                  mode: mode,
                  quality: quality,
                  onSelected: (_) {},
                ),
                const SizedBox(height: 8),
                AppPillButton(
                  label: 'Не заряжается',
                  mode: mode,
                  quality: quality,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));
        expect(
          tester.getSize(find.byType(AppSegmentedControl)).height,
          AppDimens.segmentedHeight,
        );
        expect(
          tester.getSize(find.byType(AppPillButton)).height,
          AppDimens.controlHeight,
        );
      },
    );
  }
}
