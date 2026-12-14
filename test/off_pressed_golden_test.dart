import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';

/// Pressed-state coverage for the pill: off and frosted must scale fill,
/// outline and shadow as one subtree with the same duration and curve.
///
/// Goldens are regenerated only on an approved visual state:
/// `flutter test test/off_pressed_golden_test.dart --update-goldens`.
void main() {
  const goldensDir = 'test/goldens';

  bool hasGolden(String name) => File('$goldensDir/$name').existsSync();
  final goldensSupported = Platform.isMacOS;
  bool skipGolden(String name) =>
      !goldensSupported || (!autoUpdateGoldenFiles && !hasGolden(name));

  Widget wrap(Widget child, {required bool dark}) => LiquidGlassWidgets.wrap(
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
          child: SizedBox(width: 380, child: Center(child: child)),
        ),
      ),
    ),
  );

  for (final mode in [LiquidGlassMode.off, LiquidGlassMode.frosted]) {
    for (final dark in [false, true]) {
      final name =
          'pill-pressed-${mode.name}-${dark ? 'dark' : 'light'}.png';
      testWidgets('pressed pill: $name', (tester) async {
        final gesture = await tester.createGesture(kind: PointerDeviceKind.touch);
        await tester.pumpWidget(
          wrap(
            AppPillButton(
              label: 'Не включается',
              mode: mode,
              quality: LiquidGlassTheme.maxQuality(
                mode,
                defaultTargetPlatform,
              ),
              onPressed: () {},
              leading: const Icon(Icons.power_settings_new, size: 20),
            ),
            dark: dark,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await gesture.down(tester.getCenter(find.text('Не включается')));
        await tester.pump();
        // Let the press animation reach its target scale before rasterizing.
        await tester.pump(const Duration(milliseconds: 200));
        if (skipGolden(name)) {
          await gesture.up();
          await tester.pump();
          return;
        }
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('goldens/$name'),
        );
        await gesture.up();
        await tester.pump();
      }, skip: skipGolden(name));
    }
  }
}
