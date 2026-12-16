import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';

/// Новый «лаконичный» вид AppAnswerChoices:
///
/// * компактный режим — одна капсула с равными ячейками, без разделителей,
///   один скользящий индикатор у выбранного варианта;
/// * стековый режим — полноразмерные стеклянные кнопки без внешней
///   поверхности, галочка у выбранного варианта;
/// * «—» (не проверено / не замерено) — пустое состояние: не рендерится и
///   ничего не выбрано;
/// * повторный тап по выбранному варианту снимает выбор;
/// * геометрия одинакова во всех четырёх режимах стекла.
void main() {
  Widget wrap(
    Widget child, {
    double width = 360,
    bool disableAnimations = false,
  }) => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) {
          final scaffold = Scaffold(
            body: Center(
              child: SizedBox(width: width, child: child),
            ),
          );
          return disableAnimations
              ? MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: scaffold,
                )
              : scaffold;
        },
      ),
    ),
  );

  Future<void> pumpChoices(
    WidgetTester tester, {
    required List<String> values,
    required List<String> labels,
    String? selectedValue,
    LiquidGlassMode mode = LiquidGlassMode.frosted,
    double width = 360,
    bool disableAnimations = false,
    void Function(String)? onSelected,
    VoidCallback? onDeselected,
  }) async {
    await tester.pumpWidget(
      wrap(
        AppAnswerChoices(
          values: values,
          labels: labels,
          selectedValue: selectedValue,
          onSelected: onSelected ?? (_) {},
          onDeselected: onDeselected,
          mode: mode,
          quality: LiquidGlassTheme.maxQuality(mode, TargetPlatform.macOS),
        ),
        width: width,
        disableAnimations: disableAnimations,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder selectedSemantics(String label) => find.descendant(
    of: find.byType(AppAnswerChoices),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.selected == true &&
          widget.properties.label == label,
    ),
  );

  Finder anySelectedSemantics() => find.descendant(
    of: find.byType(AppAnswerChoices),
    matching: find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.selected == true,
    ),
  );

  Finder lineSeparators() => find.descendant(
    of: find.byType(AppAnswerChoices),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.constraints?.maxWidth != null &&
          widget.constraints!.maxWidth <= 1.5,
    ),
  );

  Finder cellSemantics(String label) => find.descendant(
    of: find.byType(AppAnswerChoices),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          widget.properties.label == label,
    ),
  );

  Finder innerGlassSurfaces() => find.descendant(
    of: find.byType(AppAnswerChoices),
    matching: find.byType(GlassSurface),
  );

  testWidgets('compact: equal cells, one selected indicator, no dividers', (
    tester,
  ) async {
    await pumpChoices(
      tester,
      values: const ['не проверено', 'тока нет', 'стабильный', 'скачет'],
      labels: const ['—', 'тока нет', 'стабильный', 'скачет'],
      selectedValue: 'скачет',
    );

    // «—» — пустое состояние, сегментом не рендерится.
    expect(find.text('—'), findsNothing);
    // Ни Divider, ни контейнеров-линий шириной 1 px между ячейками.
    expect(
      find.descendant(
        of: find.byType(AppAnswerChoices),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );
    expect(lineSeparators(), findsNothing);

    // Ровно один выбранный вариант, и под ним — один скользящий индикатор:
    // капсула-основа плюс индикатор, никаких вертикальных разделителей.
    expect(selectedSemantics('скачет'), findsOneWidget);
    expect(innerGlassSurfaces(), findsNWidgets(2));

    // Ячейки равные.
    final widths = <double>[];
    for (final label in ['тока нет', 'стабильный', 'скачет']) {
      widths.add(tester.getSize(cellSemantics(label)).width);
    }
    expect(widths.first, widths[1]);
    expect(widths.first, widths[2]);

    // Крупные зоны нажатия: высота капсулы — стандартная высота сегмента.
    expect(
      tester.getSize(find.byType(AppAnswerChoices)).height,
      AppDimens.segmentedHeight,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeated tap on the selected choice clears the selection', (
    tester,
  ) async {
    var selectedCalls = 0;
    var deselectCalls = 0;
    await pumpChoices(
      tester,
      values: const ['да', 'нет'],
      labels: const ['Да', 'Нет'],
      selectedValue: 'нет',
      onSelected: (_) => selectedCalls++,
      onDeselected: () => deselectCalls++,
      mode: LiquidGlassMode.off,
    );

    await tester.tap(find.text('Нет'));
    await tester.pumpAndSettle();
    expect(deselectCalls, 1);
    expect(selectedCalls, 0);

    // Родитель снимает выбор (в приложении это _setAnswer(label, null)):
    // после перестройки ни один вариант не выбран.
    await pumpChoices(
      tester,
      values: const ['да', 'нет'],
      labels: const ['Да', 'Нет'],
      selectedValue: null,
      onSelected: (_) => selectedCalls++,
      onDeselected: () => deselectCalls++,
      mode: LiquidGlassMode.off,
    );
    expect(anySelectedSemantics(), findsNothing);
  });

  testWidgets('without onDeselected the repeated tap keeps the old contract', (
    tester,
  ) async {
    var lastSelected = '';
    await pumpChoices(
      tester,
      values: const ['да', 'нет'],
      labels: const ['Да', 'Нет'],
      selectedValue: 'да',
      onSelected: (value) => lastSelected = value,
      mode: LiquidGlassMode.off,
    );

    await tester.tap(find.text('Да'));
    await tester.pumpAndSettle();
    expect(lastSelected, 'да');
    expect(selectedSemantics('Да'), findsOneWidget);
  });

  testWidgets(
    'empty state: «не замерено» renders nothing and selects nothing',
    (tester) async {
      await pumpChoices(
        tester,
        values: const ['не проверено', 'да', 'нет'],
        labels: const ['—', 'Да', 'Нет'],
        selectedValue: 'не проверено',
        mode: LiquidGlassMode.off,
      );

      expect(find.text('—'), findsNothing);
      expect(anySelectedSemantics(), findsNothing);
      expect(find.text('Да'), findsOneWidget);
      expect(find.text('Нет'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'stacked: full-width glass rows, check on the selected, no dividers',
    (tester) async {
      const longLabel = 'очень длинный вариант ответа номер один';
      await pumpChoices(
        tester,
        values: const [longLabel, 'не проверено', 'короткий'],
        labels: const [longLabel, '—', 'короткий'],
        selectedValue: longLabel,
        width: 220,
      );

      // «—» не рендерится; строк ровно по числу видимых вариантов, внешней
      // поверхности у стека нет — по одной стеклянной поверхности на строку.
      expect(find.text('—'), findsNothing);
      expect(find.byType(GlassSurfaceButton), findsNWidgets(2));
      expect(innerGlassSurfaces(), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byType(AppAnswerChoices),
          matching: find.byType(Divider),
        ),
        findsNothing,
      );
      expect(lineSeparators(), findsNothing);

      // Галочка у выбранного варианта, строка не ниже touch target.
      expect(find.byIcon(Icons.check), findsOneWidget);
      final rows = find.byType(GlassSurfaceButton);
      for (var index = 0; index < rows.evaluate().length; index++) {
        expect(
          tester.getSize(rows.at(index)).height,
          greaterThanOrEqualTo(AppTokens.touchTarget),
        );
      }
      expect(find.text(longLabel), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('stacked: repeated tap clears the selection', (tester) async {
    var deselectCalls = 0;
    const longLabel = 'очень длинный вариант ответа номер один';
    await pumpChoices(
      tester,
      values: const [longLabel, 'короткий'],
      labels: const [longLabel, 'короткий'],
      selectedValue: longLabel,
      width: 220,
      onDeselected: () => deselectCalls++,
      mode: LiquidGlassMode.off,
    );

    await tester.tap(find.text(longLabel));
    await tester.pumpAndSettle();
    expect(deselectCalls, 1);

    // Родитель снимает выбор: галочки больше нет.
    await pumpChoices(
      tester,
      values: const [longLabel, 'короткий'],
      labels: const [longLabel, 'короткий'],
      selectedValue: null,
      width: 220,
      onDeselected: () => deselectCalls++,
      mode: LiquidGlassMode.off,
    );
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('reduce motion: selection lands via crossfade, not a spring', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (context, setState) => AppAnswerChoices(
            values: const ['не проверено', 'да', 'нет'],
            labels: const ['—', 'Да', 'Нет'],
            selectedValue: selected,
            onSelected: (value) => setState(() => selected = value),
            onDeselected: () => setState(() => selected = null),
            mode: LiquidGlassMode.off,
            quality: LiquidGlassTheme.maxQuality(
              LiquidGlassMode.off,
              TargetPlatform.macOS,
            ),
          ),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Да'));
    await tester.pumpAndSettle();
    expect(selectedSemantics('Да'), findsOneWidget);

    // Повторный тап снимает выбор и под reduce motion.
    await tester.tap(find.text('Да'));
    await tester.pumpAndSettle();
    expect(anySelectedSemantics(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('geometry is identical in all four glass modes — compact', (
    tester,
  ) async {
    final sizes = <Size>{};
    for (final mode in LiquidGlassMode.values) {
      await pumpChoices(
        tester,
        values: const ['не проверено', 'да', 'нет'],
        labels: const ['—', 'Да', 'Нет'],
        selectedValue: 'да',
        mode: mode,
      );
      sizes.add(tester.getSize(find.byType(AppAnswerChoices)));
    }
    expect(sizes.length, 1, reason: 'sizes: $sizes');
  });

  testWidgets('geometry is identical in all four glass modes — stacked', (
    tester,
  ) async {
    final sizes = <Size>{};
    const longLabel = 'очень длинный вариант ответа номер один';
    for (final mode in LiquidGlassMode.values) {
      await pumpChoices(
        tester,
        values: const [longLabel, 'короткий'],
        labels: const [longLabel, 'короткий'],
        selectedValue: longLabel,
        mode: mode,
        width: 220,
      );
      sizes.add(tester.getSize(find.byType(AppAnswerChoices)));
    }
    expect(sizes.length, 1, reason: 'sizes: $sizes');
  });
}
