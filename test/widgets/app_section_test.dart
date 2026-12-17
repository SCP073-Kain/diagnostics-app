import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_accessibility.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';

/// Coverage for [AppSection]: identical geometry across the four glass
/// modes, no blur in `off`, content unload on collapse, state survival
/// (external controllers, parent rebuilds), reduce motion, interruption
/// and font-scale robustness.
void main() {
  const contentMarker = ValueKey<String>('app-section-content-marker');
  const sectionKey = ValueKey<String>('app-section-under-test');

  Widget section({
    bool collapsible = true,
    bool initiallyExpanded = true,
    bool? expanded,
    ValueChanged<bool>? onToggle,
    String? title = 'Заголовок секции',
    Widget? child = const SizedBox(key: contentMarker, height: 60),
    Key? key,
  }) => AppSection(
    key: key ?? sectionKey,
    id: 'test-section',
    title: title,
    collapsible: collapsible,
    initiallyExpanded: initiallyExpanded,
    expanded: expanded,
    onToggle: onToggle,
    child: child,
  );

  Widget harness(
    Widget child, {
    LiquidGlassMode mode = LiquidGlassMode.off,
    bool reduceMotion = false,
    TextScaler textScaler = TextScaler.noScaling,
    String banner = '',
  }) => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: AppAccessibility(
      reduceMotion: reduceMotion,
      reduceTransparency: false,
      child: MaterialApp(
        home: Builder(
          builder: (context) => GlassModeScope(
            mode: mode,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: textScaler),
              child: Scaffold(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (banner.isNotEmpty) Text(banner),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: child,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  double sectionHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(sectionKey)).height;

  /// Collapsed expectation, aware of the SECTION_UNLOAD scheme: unload
  /// (default) removes the child from the tree, the comparison scheme (б)
  /// keeps it mounted at zero height.
  void expectCollapsed(WidgetTester tester, {String? reason}) {
    if (AppSection.unloadContent) {
      expect(find.byKey(contentMarker), findsNothing, reason: reason);
    } else {
      expect(find.byKey(contentMarker), findsOneWidget, reason: reason);
    }
  }

  testWidgets('geometry is identical in all four glass modes', (tester) async {
    final heights = <LiquidGlassMode, double>{};
    final titleTops = <LiquidGlassMode, double>{};
    final titleLefts = <LiquidGlassMode, double>{};
    final markerHeights = <LiquidGlassMode, double>{};

    for (final mode in LiquidGlassMode.values) {
      await tester.pumpWidget(harness(section(), mode: mode));
      await tester.pumpAndSettle();
      heights[mode] = sectionHeight(tester);
      final titleRect = tester.getRect(find.text('Заголовок секции'));
      titleTops[mode] = titleRect.top;
      titleLefts[mode] = titleRect.left;
      markerHeights[mode] = tester
          .getSize(find.byKey(contentMarker))
          .height;
      expect(tester.takeException(), isNull, reason: mode.name);
    }

    for (final mode in LiquidGlassMode.values) {
      expect(
        heights[mode],
        moreOrLessEquals(heights[LiquidGlassMode.off]!, epsilon: 0.5),
        reason: 'height differs in ${mode.name}',
      );
      expect(
        titleTops[mode],
        moreOrLessEquals(titleTops[LiquidGlassMode.off]!, epsilon: 0.5),
        reason: 'title top differs in ${mode.name}',
      );
      expect(
        titleLefts[mode],
        moreOrLessEquals(titleLefts[LiquidGlassMode.off]!, epsilon: 0.5),
        reason: 'title left differs in ${mode.name}',
      );
      expect(
        markerHeights[mode],
        moreOrLessEquals(markerHeights[LiquidGlassMode.off]!, epsilon: 0.5),
        reason: 'content height differs in ${mode.name}',
      );
    }
  });

  testWidgets('off mode draws no BackdropFilter, glass modes do', (
    tester,
  ) async {
    await tester.pumpWidget(harness(section(), mode: LiquidGlassMode.off));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(sectionKey),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );

    await tester.pumpWidget(harness(section(), mode: LiquidGlassMode.frosted));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(sectionKey),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapsed section unloads content, expand mounts it back', (
    tester,
  ) async {
    // The height of a header-only section: what a collapsed section must
    // collapse to (content contributes zero height).
    await tester.pumpWidget(
      harness(
        section(child: null, key: const ValueKey('header-only-probe')),
        mode: LiquidGlassMode.off,
      ),
    );
    await tester.pumpAndSettle();
    final headerOnlyHeight = tester
        .getSize(find.byKey(const ValueKey('header-only-probe')))
        .height;

    await tester.pumpWidget(
      harness(section(initiallyExpanded: false), mode: LiquidGlassMode.off),
    );
    await tester.pumpAndSettle();
    expectCollapsed(tester);
    expect(sectionHeight(tester), closeTo(headerOnlyHeight, 0.5));

    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expect(find.byKey(contentMarker), findsOneWidget);

    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expectCollapsed(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('controlled mode: field data survives collapse', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var expanded = true;

    await tester.pumpWidget(
      harness(
        StatefulBuilder(
          builder: (context, setState) => section(
            expanded: expanded,
            onToggle: (value) => setState(() => expanded = value),
            child: TextField(controller: controller),
          ),
        ),
        mode: LiquidGlassMode.off,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'привет');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expect(expanded, isFalse);
    if (AppSection.unloadContent) {
      expect(find.byType(TextField), findsNothing);
    } else {
      expect(find.byType(TextField), findsOneWidget);
    }

    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expect(expanded, isTrue);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('привет'), findsOneWidget);
    expect(controller.text, 'привет');
    expect(tester.takeException(), isNull);
  });

  testWidgets('internal state survives a parent rebuild (keyed by id)', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        section(initiallyExpanded: false),
        mode: LiquidGlassMode.off,
        banner: 'v1',
      ),
    );
    await tester.pumpAndSettle();
    expectCollapsed(tester, reason: 'collapsed after parent rebuild');

    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expect(find.byKey(contentMarker), findsOneWidget);

    // Parent rebuild: the section element is preserved by its key, so the
    // expansion state must not reset.
    await tester.pumpWidget(
      harness(
        section(initiallyExpanded: false),
        mode: LiquidGlassMode.off,
        banner: 'v2',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('v2'), findsOneWidget);
    expect(find.byKey(contentMarker), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion: no height animation, instant crossfade', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        section(initiallyExpanded: false),
        mode: LiquidGlassMode.off,
        reduceMotion: true,
      ),
    );
    await tester.pump();
    final collapsedHeight = sectionHeight(tester);

    // Expand: the content reaches its full height within the first frame —
    // no height spring.
    await tester.tap(find.text('Заголовок секции'));
    await tester.pump();
    final expandedHeight = sectionHeight(tester);
    expect(find.byKey(contentMarker), findsOneWidget);
    expect(expandedHeight - collapsedHeight, closeTo(76, 1.0));
    await tester.pumpAndSettle();
    expect(sectionHeight(tester), expandedHeight);

    // Collapse: the height stays put during the fade, then snaps shut.
    await tester.tap(find.text('Заголовок секции'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    if (AppSection.unloadContent) {
      // Fade-out plays at full height, then the content unloads.
      expect(sectionHeight(tester), expandedHeight);
      await tester.pumpAndSettle();
      expectCollapsed(tester);
      expect(sectionHeight(tester), collapsedHeight);
    } else {
      // Comparison scheme (б): the height snaps shut instantly, the child
      // stays mounted.
      await tester.pumpAndSettle();
      expect(sectionHeight(tester), collapsedHeight);
      expectCollapsed(tester);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('interrupting the spring mid-flight keeps state consistent', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(section(), mode: LiquidGlassMode.off),
    );
    await tester.pumpAndSettle();
    final expandedHeight = sectionHeight(tester);

    // Collapse, interrupt with an expand, then let it settle open.
    await tester.tap(find.text('Заголовок секции'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final midHeight = sectionHeight(tester);
    expect(midHeight, lessThan(expandedHeight));
    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expect(find.byKey(contentMarker), findsOneWidget);
    // The spring settles sub-pixel short of 1.0; the height must match.
    expect(sectionHeight(tester), closeTo(expandedHeight, 0.1));

    // Collapse fully, then expand and interrupt with a collapse: the
    // spring retargets from the mid-flight value and settles shut.
    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expectCollapsed(tester);
    await tester.tap(find.text('Заголовок секции'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('Заголовок секции'));
    await tester.pumpAndSettle();
    expectCollapsed(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('title is not clipped at font scales 1.0 / 1.3 / 2.0', (
    tester,
  ) async {
    const longTitle =
        'Очень длинный заголовок секции, который обязан переноситься '
        'на несколько строк при увеличенном масштабе шрифта';
    for (final scale in [1.0, 1.3, 2.0]) {
      await tester.pumpWidget(
        harness(
          section(title: longTitle),
          mode: LiquidGlassMode.off,
          textScaler: TextScaler.linear(scale),
        ),
      );
      await tester.pumpAndSettle();

      final sectionRect = tester.getRect(find.byKey(sectionKey));
      final titleRect = tester.getRect(find.text(longTitle));
      expect(
        sectionRect.contains(titleRect.topLeft) &&
            sectionRect.contains(titleRect.bottomRight),
        isTrue,
        reason: 'title clipped at scale $scale',
      );
      expect(tester.takeException(), isNull, reason: 'scale $scale');
    }
  });
}
