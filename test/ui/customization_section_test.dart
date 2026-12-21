import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «Кастомизация» на «О тестере»: порядок разделов, синхронный дубль
/// переключателя темы, сохранение акцента и побитовая идентичность палитры
/// «По умолчанию» прежнему оформлению.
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

  Widget app([Map<String, Object> extraPreferences = const {}]) {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> seedPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'diag_scroll_hint_intake_v1': true,
      'diag_scroll_hint_journal_v1': true,
      'diag_scroll_hint_stats_v1': true,
      'diag_scroll_hint_about_v1': true,
      'diag_scroll_hint_glass_v1': true,
      ...values,
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  /// Scrolls the lazy about list until [target] mounts, then aligns it at
  /// 0.3 of the viewport — clear of the floating capsule (its height grows
  /// with the text scale) and of the tap-to-reveal strip. Jump, not a driven
  /// scroll: an animated ensureVisible deadlocks the test clock.
  Future<void> scrollIntoBand(WidgetTester tester, Finder target) async {
    // The about list is lazy and a fast fling skips past the section between
    // frames: drag in small steps and re-check after each.
    for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.3);
    await tester.pumpAndSettle();
  }

  Future<void> openCustomization(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
    await tester.pumpAndSettle();
    await scrollIntoBand(tester, find.text('Кастомизация'));
    // pumpWidget reuses the State across iterations of the mode matrix, so
    // the section may already be expanded from a previous iteration.
    final alreadyExpanded = find
        .byKey(const ValueKey('accent-swatch-default'))
        .evaluate()
        .isNotEmpty;
    if (!alreadyExpanded) {
      await tester.tap(find.text('Кастомизация'));
      await tester.pumpAndSettle();
    }
  }

  /// Taps a target that would otherwise sit flush against the viewport top
  /// edge under the floating capsule or the tap-to-reveal strip.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await scrollIntoBand(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Drags the list back to its top edge: the overscroll (and the upward
  /// travel) force the floating header capsule visible again.
  Future<void> revealHeader(WidgetTester tester) async {
    final list = find.byType(ListView).first;
    for (var i = 0; i < 10; i++) {
      await tester.fling(list, const Offset(0, 900), 1200);
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('section sits between «Как это работает» and '
      '«Экран и плавность» and collapses with a summary', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(434, 940));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('bottom-nav-about')));
    await tester.pumpAndSettle();

    // Order of the section titles inside the lazy about list.
    final list = find.byType(ListView).first;
    final overview = find.text('Как это работает');
    final customization = find.text('Кастомизация');
    final display = find.text('Экран и плавность');
    await tester.ensureVisible(overview);
    await tester.pumpAndSettle();
    expect(customization, findsOneWidget);
    expect(
      tester.getRect(customization).top,
      greaterThan(tester.getRect(overview).top),
    );
    await tester.ensureVisible(display);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(display).top,
      greaterThan(tester.getRect(customization).top),
    );

    // Collapsed by default: the content is unloaded from the tree; the
    // header still shows the one-line summary.
    expect(find.byKey(const ValueKey('accent-swatch-default')), findsNothing);
    expect(find.textContaining('Тема:'), findsOneWidget);

    // Expand: three groups render; collapse unloads again. The support
    // section increased the list height, so aligning display at the top
    // edge scrolls customization out of view — bring it back first, or the
    // tap misses the collapsed summary.
    await scrollIntoBand(tester, customization);
    await tester.tap(customization);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('accent-swatch-default')), findsOneWidget);
    expect(find.text('Тема'), findsOneWidget);
    expect(find.text('Цвета'), findsOneWidget);
    expect(find.text('Жидкое стекло'), findsOneWidget);
    await tester.tap(customization);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('accent-swatch-default')), findsNothing);
    // The collapsed section still sits in the (lazy) list with its header.
    expect(list, findsOneWidget);
  });

  testWidgets('theme switch and header button are one source of truth in '
      'both directions', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(434, 940));
    await pumpApp(tester);

    // From the section: switch to dark — the header flips to light icon.
    await openCustomization(tester);
    await tester.tap(find.text('Тёмная'));
    await tester.pumpAndSettle();
    // The scroll into the band hid the floating header: reveal it first.
    await revealHeader(tester);
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
    expect(find.byIcon(Icons.dark_mode), findsNothing);

    // From the header: back to light — the section switch follows.
    await tester.tap(find.byIcon(Icons.light_mode));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.dark_mode), findsOneWidget);
    expect(find.byIcon(Icons.light_mode), findsNothing);

    // The choice survives a tab switch and app recreation.
    await tester.tap(find.byKey(const ValueKey('bottom-nav-intake')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('diag_theme_mode_v7'), 'dark');
    await pumpApp(tester);
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getString('diag_theme_mode_v7'), 'dark');
  });

  testWidgets('«Система» follows the platform brightness; the header tap '
      'switches to an explicit value', (tester) async {
    await seedPreferences({'diag_theme_mode_v7': 'system'});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(434, 940));
    await pumpApp(tester);

    // The test platform is light: the header shows the dark toggle, and the
    // segment sits on «Система».
    expect(find.byIcon(Icons.dark_mode), findsOneWidget);
    await openCustomization(tester);
    expect(find.text('Система'), findsOneWidget);

    // Tapping the header leaves the system-following mode at an explicit
    // dark value — what the dark_mode icon advertises.
    await revealHeader(tester);
    await tester.tap(find.byIcon(Icons.dark_mode));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('diag_theme_mode_v7'), 'dark');
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
  });

  testWidgets('accent choice persists and the default reproduces the '
      'pre-customization scheme bit for bit', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(434, 940));
    await pumpApp(tester);

    await openCustomization(tester);
    await tapVisible(tester, find.byKey(const ValueKey('accent-swatch-green')));

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('diag_accent_seed_v1'), 'green');

    // Unknown stored ids fall back to the default palette.
    expect(AppTokens.accentSeed('green'), const Color(0xff2e7d32));
    expect(AppTokens.accentSeed('missing'), LiquidGlassTheme.seedColor);

    // The default palette seed is bitwise the historical app seed.
    expect(
      AppTokens.accentSeed(AppTokens.defaultAccentId),
      LiquidGlassTheme.seedColor,
    );
    final defaultScheme = ColorScheme.fromSeed(
      seedColor: AppTokens.accentSeed(AppTokens.defaultAccentId),
      brightness: Brightness.light,
    );
    final referenceScheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: Brightness.light,
    );
    expect(defaultScheme.primary, referenceScheme.primary);
    expect(defaultScheme.onPrimary, referenceScheme.onPrimary);
    expect(
      defaultScheme.secondaryContainer,
      referenceScheme.secondaryContainer,
    );
  });

  testWidgets('every accent palette passes the enforced contrast pairs in '
      'both themes', (tester) async {
    double luminance(Color color) => color.computeLuminance();
    double contrast(Color foreground, Color background) {
      final l1 = luminance(foreground);
      final l2 = luminance(background);
      final lighter = l1 > l2 ? l1 : l2;
      final darker = l1 > l2 ? l2 : l1;
      return (lighter + 0.05) / (darker + 0.05);
    }

    for (final palette in AppTokens.accents) {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: palette.seed,
          brightness: brightness,
        );
        // Выбранная пилюля сайдбара: подпись на заливке, страница.
        final page = contrast(scheme.onPrimary, scheme.primary);
        expect(
          page,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.id}/${brightness.name}: onPrimary/primary',
        );
        // Под затемнением порог 3:1 (скрим составляется так же, как в
        // glass_contrast_report_test).
        final scrimmed = contrast(
          scheme.onPrimary,
          Color.alphaBlend(AppTokens.scrim(brightness), scheme.primary),
        );
        expect(
          scrimmed,
          greaterThanOrEqualTo(3.0),
          reason: '${palette.id}/${brightness.name}: under scrim',
        );
      }
    }
  });

  testWidgets('section content has no overflow at 200% text scale on the '
      'phone width in every glass mode', (tester) async {
    await seedPreferences({});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(
      () => tester.platformDispatcher.clearTextScaleFactorTestValue(),
    );
    await tester.binding.setSurfaceSize(const Size(434, 940));

    for (final mode in const ['full', 'simplified', 'frosted', 'off']) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'diag_liquid_glass_mode_v1': mode,
        'diag_scroll_hint_intake_v1': true,
        'diag_scroll_hint_journal_v1': true,
        'diag_scroll_hint_stats_v1': true,
        'diag_scroll_hint_about_v1': true,
        'diag_scroll_hint_glass_v1': true,
      });
      await pumpApp(tester);
      await openCustomization(tester);
      expect(
        tester.takeException(),
        isNull,
        reason: 'mode $mode: unexpected exception',
      );
      // Все группы и выбор режима отрисованы.
      expect(find.text('Жидкое стекло'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('accent-swatch-default')),
        findsOneWidget,
      );
    }
  });
}
