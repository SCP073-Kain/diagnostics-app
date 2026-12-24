import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/navigation/nav_resolver.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

const barKey = ValueKey('bottom-bar');

Finder bar() => find.byKey(barKey);

/// A phone-sized surface with the real mobile bottom bar. Selection is
/// observable through [selected] so gestures can be verified end to end.
///
/// R2: the manual fold (vertical pull, handle tap) is removed — the bar
/// collapses into the bubble only while the drawer is open, so these tests
/// cover only the tab swipe and the drawer morph.
Widget mobileHarness({
  required ValueNotifier<int> selected,
  LiquidGlassMode mode = LiquidGlassMode.off,
  bool reduceMotion = false,
  bool disableAnimations = false,
  bool reduceTransparency = false,
  bool collapsed = false,
}) {
  return LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: AppAccessibility(
      reduceMotion: reduceMotion,
      reduceTransparency: reduceTransparency,
      child: MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Scaffold(
            backgroundColor: Colors.white,
            body: const SizedBox.expand(),
            bottomNavigationBar: ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, value, _) => AppCollapsingBottomBar(
                key: ValueKey(
                  'bar-${mode.name}-$reduceMotion-$disableAnimations',
                ),
                selectedIndex: value,
                onSelected: (index) => selected.value = index,
                mode: mode,
                quality: LiquidGlassTheme.maxQuality(
                  mode,
                  TargetPlatform.android,
                ),
                collapsed: collapsed,
                bubbleIcon: Icons.devices,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pumps a frame to start a spring, then lets it settle over fixed frames
/// (shader glass keeps animating, so pumpAndSettle is not an option).
Future<void> settleSpring(WidgetTester tester) async {
  await tester.pump();
  for (var frame = 0; frame < 16; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  testWidgets('narrow 360×800: the resting bar spans the slot with four tabs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);

    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    expect(bar(), findsOneWidget);
    // The manual fold handle is gone: no handle keys anywhere.
    expect(find.byKey(const ValueKey('bottom-bar-handle')), findsNothing);
    expect(
      find.byKey(const ValueKey('bottom-bar-handle-capsule')),
      findsNothing,
    );
    final initial = tester.getRect(bar());
    expect(initial.height, GlassTokens.barHeight);
    expect(initial.width, greaterThan(initial.height));
    for (final tab in ['intake', 'journal', 'statistics', 'about']) {
      expect(find.byKey(ValueKey('bottom-nav-$tab')), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('bottom-nav-device')),
      findsNothing,
      reason: '«Устройство» is drawer-only (R2)',
    );
    expect(selected.value, 0);
  });

  testWidgets('horizontal swipe right from the first tab switches to the next '
      'tab in every glass mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final mode in LiquidGlassMode.values) {
      final selected = ValueNotifier<int>(0);
      await tester.pumpWidget(mobileHarness(selected: selected, mode: mode));
      await tester.pump(const Duration(milliseconds: 400));

      final rect = tester.getRect(bar());
      final slot = rect.width / 4;
      await tester.dragFrom(
        Offset(rect.center.dx, rect.bottom - 12),
        Offset(slot, 0),
      );
      await settleSpring(tester);
      expect(
        selected.value,
        1,
        reason: 'swipe right must move to the next tab in ${mode.name}',
      );

      // Swipe left returns to the previous tab.
      final rect2 = tester.getRect(bar());
      await tester.dragFrom(
        Offset(rect2.center.dx, rect2.bottom - 12),
        Offset(-rect2.width / 4, 0),
      );
      await settleSpring(tester);
      expect(
        selected.value,
        0,
        reason: 'swipe left must move to the previous tab in ${mode.name}',
      );
    }
  });

  testWidgets('bar swipe follows the finger: left → previous, right → next',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(2);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(bar());
    final slot = rect.width / 4;

    // Finger left → the PREVIOUS bar item.
    await tester.dragFrom(
      Offset(rect.center.dx, rect.bottom - 12),
      Offset(-slot, 0),
    );
    await settleSpring(tester);
    expect(selected.value, 1);

    // Finger right → the NEXT bar item.
    final rect2 = tester.getRect(bar());
    await tester.dragFrom(
      Offset(rect2.center.dx, rect2.bottom - 12),
      Offset(slot, 0),
    );
    await settleSpring(tester);
    expect(selected.value, 2);
  });

  testWidgets('bar flick commits exactly one step', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(1);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(bar());
    final swipe = await tester.startGesture(
      Offset(rect.center.dx, rect.bottom - 12),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 100),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 110),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await swipe.moveBy(
      const Offset(4, 0),
      timeStamp: const Duration(milliseconds: 130),
    );
    await swipe.up(timeStamp: const Duration(milliseconds: 140));
    await settleSpring(tester);
    expect(selected.value, 2);
  });

  testWidgets('release velocity decides the tab', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // A short fast flick to the right (well under half a slot) still moves
    // to the next tab: the release velocity is handed to the settle spring.
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));
    final rect = tester.getRect(bar());
    final swipe = await tester.startGesture(
      Offset(rect.center.dx, rect.bottom - 12),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 100),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 110),
    );
    await swipe.moveBy(
      const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await swipe.moveBy(
      const Offset(5, 0),
      timeStamp: const Duration(milliseconds: 130),
    );
    await swipe.up(timeStamp: const Duration(milliseconds: 140));
    await settleSpring(tester);
    expect(selected.value, 1);
  });

  testWidgets('a drag never starts inside the system back-gesture zone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    // Without system gesture insets the reserved zone is the first 24 dp of
    // the screen; the glass surface starts at 21 dp (barHorizontalPadding),
    // so a drag at its very left edge falls inside the zone and must not
    // move the indicator or commit a tab — the gesture belongs to the
    // system.
    final rect = tester.getRect(bar());
    expect(rect.left, lessThanOrEqualTo(NavResolver.backGestureMargin + 1));
    await tester.dragFrom(
      Offset(rect.left + 2, rect.center.dy),
      const Offset(-120, 0),
    );
    await settleSpring(tester);
    expect(selected.value, 0, reason: 'the back-gesture zone owns the drag');
  });

  testWidgets('horizontal swipe switches items without scrolling the menu', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(bar());
    final journal = find.byKey(const ValueKey('bottom-nav-journal'));
    final before = tester.getRect(journal);
    final gesture = await tester.startGesture(
      Offset(rect.center.dx, rect.bottom - 12),
    );
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    // The menu itself stays pinned: only the selection pill previews the
    // neighbouring item; the tab labels do not scroll.
    expect(tester.getRect(journal), before);
    await gesture.up();
    await settleSpring(tester);
    expect(selected.value, 1);
  });

  testWidgets('reduce motion keeps the same results with no animation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final variant in const [
      (reduceMotion: true, disableAnimations: false),
      (reduceMotion: false, disableAnimations: true),
    ]) {
      final selected = ValueNotifier<int>(0);
      await tester.pumpWidget(
        mobileHarness(
          selected: selected,
          reduceMotion: variant.reduceMotion,
          disableAnimations: variant.disableAnimations,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // A swipe still changes the tab, landing on the target immediately.
      final rect = tester.getRect(bar());
      await tester.dragFrom(
        Offset(rect.center.dx, rect.bottom - 12),
        Offset(rect.width / 4, 0),
      );
      await tester.pump();
      expect(selected.value, 1);
    }
  });

  testWidgets('reduce transparency keeps bar geometry and thickens the fill', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const bubble = ValueKey('bottom-bar-bubble');

    Future<(Rect, Color?, int)> pump({required bool rt}) async {
      final selected = ValueNotifier<int>(0);
      await tester.pumpWidget(
        mobileHarness(
          selected: selected,
          mode: LiquidGlassMode.frosted,
          reduceTransparency: rt,
          collapsed: true,
        ),
      );
      await settleSpring(tester);
      final rect = tester.getRect(find.byKey(bubble));
      final surface = tester.widget<GlassSurface>(find.byKey(bubble));
      final backdrops = tester
          .widgetList<BackdropFilter>(
            find.descendant(
              of: find.byKey(bubble),
              matching: find.byType(BackdropFilter),
            ),
          )
          .length;
      return (rect, surface.tintColor, backdrops);
    }

    final (plainRect, plainTint, plainBackdrops) = await pump(rt: false);
    final (denseRect, denseTint, denseBackdrops) = await pump(rt: true);

    // Same geometry in both variants: thickening the fill never reflows.
    expect(denseRect, plainRect);
    // The blur stays in place under reduce transparency.
    expect(plainBackdrops, greaterThan(0));
    expect(denseBackdrops, plainBackdrops);

    // The collapsed bubble fill matches the densified panel fill lifted by
    // the drawer scrim (the widget computes it from the same tokens).
    final element = tester.element(find.byKey(bubble));
    final scheme = Theme.of(element).colorScheme;
    final brightness = Theme.of(element).brightness;
    final scrim = AppTokens.scrim(brightness);
    double lift(double v) => math.min(1.0, v / (1 - scrim.a));
    Color lifted(Color target) => Color.from(
      alpha: target.a,
      red: lift(target.r),
      green: lift(target.g),
      blue: lift(target.b),
    );
    Color bubbleFill(style) =>
        lifted(GlassTokens.fill(scheme, brightness, style, panel: true));
    final denseFill = bubbleFill(
      GlassTokens.styleOf(LiquidGlassMode.frosted).densified(),
    );
    final plainFill = bubbleFill(GlassTokens.styleOf(LiquidGlassMode.frosted));

    expect(denseTint, denseFill, reason: 'reduce transparency densifies');
    expect(plainTint, plainFill);
    expect(denseTint, isNot(plainTint));
  });

  testWidgets('wide desktop layout has no mobile bar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    LaunchIntro.enabled = false;
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      LiquidGlassWidgets.wrap(
        brightnessResolver: Theme.maybeBrightnessOf,
        theme: const GlassThemeData.ios26(),
        child: DiagnosticApp(dataset: dataset),
      ),
    );
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(GlassSidebar).evaluate().isNotEmpty) break;
    }

    expect(find.byType(GlassSidebar), findsOneWidget);
    expect(find.byType(GlassSidebarDestination), findsNWidgets(5));
    expect(find.byType(AppCollapsingBottomBar), findsNothing);
    expect(bar(), findsNothing);
    expect(find.byKey(const ValueKey('bottom-bar-handle')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
