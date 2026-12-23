import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

const handleKey = ValueKey('bottom-bar-handle');
const capsuleKey = ValueKey('bottom-bar-handle-capsule');
const barKey = ValueKey('bottom-bar');

Finder handle() => find.byKey(handleKey);
Finder capsule() => find.byKey(capsuleKey);
Finder bar() => find.byKey(barKey);

/// A phone-sized surface with the real mobile bottom bar. Selection is
/// observable through [selected] so gestures can be verified end to end.
Widget mobileHarness({
  required ValueNotifier<int> selected,
  LiquidGlassMode mode = LiquidGlassMode.off,
  bool reduceMotion = false,
  bool disableAnimations = false,
}) {
  return LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: AppAccessibility(
      reduceMotion: reduceMotion,
      reduceTransparency: false,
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
                collapsed: false,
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

  testWidgets('narrow 360×800: handle is visible, follows the finger and '
      'folds the panel', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);

    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    expect(bar(), findsOneWidget);
    expect(handle(), findsOneWidget);
    expect(capsule(), findsOneWidget);
    // The visible capsule uses the design-system capsule radius.
    final capsuleBox = tester.widget<DecoratedBox>(capsule());
    final decoration = capsuleBox.decoration as BoxDecoration;
    expect(
      decoration.borderRadius,
      BorderRadius.circular(AppTokens.radiusCapsule),
    );
    expect(tester.getSize(capsule()), const Size(36, 4));

    final initial = tester.getRect(bar());
    expect(initial.height, GlassTokens.barHeight);
    expect(initial.width, greaterThan(initial.height));

    // Pull down: the panel's top edge follows the finger 1:1 while its
    // bottom edge stays anchored above the system gesture area.
    final gesture = await tester.startGesture(tester.getCenter(handle()));
    // The first ~18 px are the gesture slop: the drag starts, then the panel
    // begins to follow the finger.
    for (var step = 0; step < 5; step++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final mid = tester.getRect(bar());
    expect(mid.height, lessThan(initial.height));
    expect(mid.height, greaterThan(GlassTokens.barFoldedHeight));
    expect(mid.bottom, moreOrLessEquals(initial.bottom, epsilon: 0.01));
    expect(capsule(), findsOneWidget);

    for (var step = 0; step < 4; step++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settleSpring(tester);

    final folded = tester.getRect(bar());
    expect(
      folded.height,
      moreOrLessEquals(GlassTokens.barFoldedHeight, epsilon: 0.5),
    );
    expect(
      folded.width,
      moreOrLessEquals(GlassTokens.barFoldedWidth, epsilon: 0.5),
    );
    expect(find.byKey(const ValueKey('bottom-nav-intake')), findsNothing);
    expect(handle(), findsOneWidget);
    final semantics = tester.widget<Semantics>(handle());
    expect(semantics.properties.label, 'Развернуть нижнюю панель');
    expect(selected.value, 0, reason: 'folding must not change the section');
  });

  testWidgets('tapping the handle toggles the panel, like the drag', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);

    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(handle());
    await settleSpring(tester);
    expect(
      tester.getRect(bar()).height,
      moreOrLessEquals(GlassTokens.barFoldedHeight, epsilon: 0.5),
    );
    expect(find.byKey(const ValueKey('bottom-nav-intake')), findsNothing);
    expect(handle(), findsOneWidget);

    await tester.tap(handle());
    await settleSpring(tester);
    expect(
      tester.getRect(bar()).height,
      moreOrLessEquals(GlassTokens.barHeight, epsilon: 0.5),
    );
    expect(find.byKey(const ValueKey('bottom-nav-intake')), findsOneWidget);
    expect(selected.value, 0);
  });

  testWidgets('the handle is a semantic button and works from the keyboard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = ValueNotifier<int>(0);

    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));

    final handleSemantics = tester.widget<Semantics>(handle());
    expect(handleSemantics.properties.button, isTrue);
    expect(handleSemantics.properties.expanded, isTrue);
    expect(handleSemantics.properties.label, 'Свернуть нижнюю панель');
    expect(handleSemantics.properties.hint, contains('Потяните панель вниз'));
    expect(handleSemantics.properties.onTap, isNotNull);
    expect(handleSemantics.properties.onCollapse, isNotNull);
    expect(handleSemantics.properties.onExpand, isNull);

    // Tab reaches the focusable handle; Enter activates the same toggle as
    // the tap (TalkBack's onTap is wired to the identical callback).
    const handleButtonKey = ValueKey('bottom-bar-handle-button');
    for (var press = 0; press < 8; press++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focusedInk = FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<InkWell>();
      if (focusedInk?.key == handleButtonKey) break;
    }
    final focusedInk = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<InkWell>();
    expect(focusedInk?.key, handleButtonKey);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settleSpring(tester);
    expect(
      tester.getRect(bar()).height,
      moreOrLessEquals(GlassTokens.barFoldedHeight, epsilon: 0.5),
    );

    // The collapsed handle exposes the expand semantics and arrow shortcuts.
    final collapsedSemantics = tester.widget<Semantics>(handle());
    expect(collapsedSemantics.properties.expanded, isFalse);
    expect(collapsedSemantics.properties.label, 'Развернуть нижнюю панель');
    expect(collapsedSemantics.properties.onExpand, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settleSpring(tester);
    expect(
      tester.getRect(bar()).height,
      moreOrLessEquals(GlassTokens.barHeight, epsilon: 0.5),
    );
  });

  testWidgets('horizontal swipe left from the first tab switches to the next '
      'tab in every glass mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final mode in LiquidGlassMode.values) {
      final selected = ValueNotifier<int>(0);
      await tester.pumpWidget(mobileHarness(selected: selected, mode: mode));
      await tester.pump(const Duration(milliseconds: 400));

      final rect = tester.getRect(bar());
      final slot = rect.width / 4;
      // Start below the handle so the drag is a tab swipe, not a handle pull.
      await tester.dragFrom(
        Offset(rect.center.dx, rect.bottom - 12),
        Offset(-slot, 0),
      );
      await settleSpring(tester);
      expect(
        selected.value,
        1,
        reason: 'swipe left must move to the next tab in ${mode.name}',
      );

      // Swipe right returns to the previous tab.
      final rect2 = tester.getRect(bar());
      await tester.dragFrom(
        Offset(rect2.center.dx, rect2.bottom - 12),
        Offset(rect2.width / 4, 0),
      );
      await settleSpring(tester);
      expect(
        selected.value,
        0,
        reason: 'swipe right must move to the previous tab in ${mode.name}',
      );
    }
  });

  testWidgets('release velocity decides the tab and fold targets', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // A short fast flick (well under half a slot) still moves to the next
    // tab: the release velocity is handed to the settle spring.
    final selected = ValueNotifier<int>(0);
    await tester.pumpWidget(mobileHarness(selected: selected));
    await tester.pump(const Duration(milliseconds: 400));
    final rect = tester.getRect(bar());
    final swipe = await tester.startGesture(
      Offset(rect.center.dx, rect.bottom - 12),
    );
    await swipe.moveBy(
      const Offset(-10, 0),
      timeStamp: const Duration(milliseconds: 100),
    );
    await swipe.moveBy(
      const Offset(-10, 0),
      timeStamp: const Duration(milliseconds: 110),
    );
    await swipe.moveBy(
      const Offset(-10, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await swipe.moveBy(
      const Offset(-5, 0),
      timeStamp: const Duration(milliseconds: 130),
    );
    await swipe.up(timeStamp: const Duration(milliseconds: 140));
    await settleSpring(tester);
    expect(selected.value, 1);

    // A short fast pull down from the handle also folds the panel, even
    // though the drag distance alone is below the halfway point.
    final selected2 = ValueNotifier<int>(0);
    await tester.pumpWidget(mobileHarness(selected: selected2));
    await tester.pump(const Duration(milliseconds: 400));
    final pull = await tester.startGesture(tester.getCenter(handle()));
    await pull.moveBy(
      const Offset(0, 10),
      timeStamp: const Duration(milliseconds: 100),
    );
    await pull.moveBy(
      const Offset(0, 10),
      timeStamp: const Duration(milliseconds: 110),
    );
    await pull.moveBy(
      const Offset(0, 4),
      timeStamp: const Duration(milliseconds: 120),
    );
    await pull.moveBy(
      const Offset(0, 4),
      timeStamp: const Duration(milliseconds: 130),
    );
    await pull.moveBy(
      const Offset(0, 4),
      timeStamp: const Duration(milliseconds: 140),
    );
    await pull.up(timeStamp: const Duration(milliseconds: 150));
    await settleSpring(tester);
    expect(
      tester.getRect(bar()).height,
      moreOrLessEquals(GlassTokens.barFoldedHeight, epsilon: 0.5),
    );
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
    await gesture.moveBy(const Offset(-24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(-24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(-24, 0));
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

      // Tap folds instantly: one frame after the tap the pill is already at
      // its final height (no spring frames are needed).
      await tester.tap(handle());
      await tester.pump();
      expect(
        tester.getRect(bar()).height,
        moreOrLessEquals(GlassTokens.barFoldedHeight, epsilon: 0.01),
      );

      await tester.tap(handle());
      await tester.pump();
      expect(
        tester.getRect(bar()).height,
        moreOrLessEquals(GlassTokens.barHeight, epsilon: 0.01),
      );

      // A swipe still changes the tab, landing on the target immediately.
      final rect = tester.getRect(bar());
      await tester.dragFrom(
        Offset(rect.center.dx, rect.bottom - 12),
        Offset(-rect.width / 4, 0),
      );
      await tester.pump();
      expect(selected.value, 1);
    }
  });

  testWidgets('wide desktop layout has no mobile bar or handle', (
    tester,
  ) async {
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
    expect(handle(), findsNothing);
    expect(capsule(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
