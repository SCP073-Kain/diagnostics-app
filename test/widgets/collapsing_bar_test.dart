import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/ui/motion/motion.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';

/// Harness for the morphing bottom bar: the bar sits in the narrow
/// `bottomNavigationBar` slot at a phone-sized surface.
Widget app({
  required bool collapsed,
  bool disableAnimations = false,
  int? selectedIndex = 0,
}) {
  return LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: const SizedBox.expand(),
          bottomNavigationBar: AppCollapsingBottomBar(
            selectedIndex: selectedIndex,
            onSelected: (_) {},
            mode: LiquidGlassMode.off,
            quality: LiquidGlassTheme.maxQuality(
              LiquidGlassMode.off,
              TargetPlatform.android,
            ),
            collapsed: collapsed,
            bubbleIcon: Icons.devices,
          ),
        ),
      ),
    ),
  );
}

Finder barSurface() => find.byKey(const ValueKey('bottom-bar'));

Finder bubbleSurface() => find.byKey(const ValueKey('bottom-bar-bubble'));

Opacity tabOpacity(WidgetTester tester, String tabKey) =>
    tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byKey(ValueKey('bottom-nav-$tabKey')),
            matching: find.byType(Opacity),
          )
          .first,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('t = 0: the expanded bar shows all four tabs', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: false));
    await tester.pump(const Duration(milliseconds: 400));

    expect(barSurface(), findsOneWidget);
    expect(bubbleSurface(), findsNothing);
    for (final tab in ['intake', 'journal', 'statistics', 'about']) {
      expect(find.byKey(ValueKey('bottom-nav-$tab')), findsOneWidget);
    }
    // Labels are fully laid out (opacity and height factor 1).
    expect(tabOpacity(tester, 'journal').opacity, 1);
    // The resting surface spans the padded slot, taller than wide per tab.
    final rect = tester.getRect(barSurface());
    expect(rect.width, greaterThan(rect.height));
    // Radius is always half the height (capsule), never a fixed square
    // corner.
    final surface = tester.widget<GlassSurface>(barSurface());
    expect(surface.borderRadius, rect.height / 2);
  });

  testWidgets('t ≈ 0.5: mid-flight there is no overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: false));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pumpWidget(app(collapsed: true));
    // The state is preserved across the collapsed flip, so the collapse
    // controller is mid-flight after half of its duration.
    await tester.pump();
    await tester.pump(MotionDurations.bottomBarCollapseDuration ~/ 2);

    expect(tester.takeException(), isNull);
    // The panel is one surface whose key follows the collapsed state.
    final rect = tester.getRect(bubbleSurface());
    const height = GlassTokens.barHeight;
    // Shrinking monotonically between the resting capsule and the bubble.
    expect(rect.width, lessThan(480 - GlassTokens.barHorizontalPadding * 2));
    expect(rect.width, greaterThan(height));
    // The panel stays pinned to the bottom-right corner.
    expect(rect.right, greaterThan(480 - 120));
    expect(rect.bottom, greaterThan(900 - 120));
  });

  testWidgets('t = 1: circle bubble with only the active tab', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: false));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(app(collapsed: true));
    await tester.pumpAndSettle();

    final rect = tester.getRect(bubbleSurface());
    const height = GlassTokens.barHeight;
    // width == height: a circle, no straight corners left.
    expect(rect.width, moreOrLessEquals(height, epsilon: 0.1));
    expect(rect.height, moreOrLessEquals(height, epsilon: 0.1));
    final surface = tester.widget<GlassSurface>(bubbleSurface());
    // Stadium/circle: the radius is exactly half the height.
    expect(surface.borderRadius, height / 2);
    // The inactive tabs have left the tree, not merely faded out.
    expect(find.text('Журнал'), findsNothing);
    expect(find.text('Статистика'), findsNothing);
    expect(find.text('О тестере'), findsNothing);
    expect(tabOpacity(tester, 'intake').opacity, 1);
    // The active tab stays fully visible and pinned to the bubble's centre.
    final activeIcon = tester.getCenter(
      find.descendant(
        of: find.byKey(const ValueKey('bottom-nav-intake')),
        matching: find.byType(Icon),
      ),
    );
    expect((activeIcon.dx - rect.center.dx).abs(), lessThan(0.5));
    expect((activeIcon.dy - rect.center.dy).abs(), lessThan(0.5));
  });

  testWidgets('opening then closing mid-flight settles expanded, no jump', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: false));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pumpWidget(app(collapsed: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Interrupt: expand from the current t.
    await tester.pumpWidget(app(collapsed: false));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final rect = tester.getRect(barSurface());
    expect(rect.width, greaterThan(rect.height));
    expect(tabOpacity(tester, 'journal').opacity, 1);
  });

  testWidgets('disableAnimations switches instantly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: false, disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pumpWidget(app(collapsed: true, disableAnimations: true));
    await tester.pump();

    final rect = tester.getRect(bubbleSurface());
    expect(rect.width, moreOrLessEquals(GlassTokens.barHeight, epsilon: 0.1));
    expect(rect.height, moreOrLessEquals(GlassTokens.barHeight, epsilon: 0.1));
  });

  testWidgets('a section without a bar tab shows its bubble icon', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(collapsed: true, selectedIndex: null));
    await tester.pumpAndSettle();

    final rect = tester.getRect(bubbleSurface());
    // «Устройство»: the bubble icon is centred, on full-opacity onSurface.
    final iconCenter = tester.getCenter(find.byIcon(Icons.devices));
    expect((iconCenter.dx - rect.center.dx).abs(), lessThan(0.5));
    expect((iconCenter.dy - rect.center.dy).abs(), lessThan(0.5));
    final icon = tester.widget<Icon>(find.byIcon(Icons.devices));
    // The bubble icon is lifted by the drawer scrim factor so it lands on
    // the menu's full-opacity onSurface once the route dims it.
    final scheme = Theme.of(tester.element(find.byIcon(Icons.devices)))
        .colorScheme;
    final scrimAlpha = AppTokens.scrim(Brightness.light).a;
    double lift(double v) => (v / (1 - scrimAlpha)).clamp(0.0, 1.0);
    final expected = Color.from(
      alpha: scheme.onSurface.a,
      red: lift(scheme.onSurface.r),
      green: lift(scheme.onSurface.g),
      blue: lift(scheme.onSurface.b),
    );
    expect(icon.color, expected);
  });
}
