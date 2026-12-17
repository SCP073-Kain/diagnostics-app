import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lean intake layout: the save dialog keeps only the cause and the
/// confirmation, the primary action spans the full width with two equal
/// halves below, and labels never clip at large accessibility text sizes.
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

  Widget app() {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  Future<void> selectComplaint(WidgetTester tester) async {
    await tester.tap(find.text('Не заряжается').first);
    await tester.pumpAndSettle();
  }

  /// Reveals [finder] for a tap: `ensureVisible` aligns the target with the
  /// viewport top, which the floating header capsule overlays; aligning at
  /// 0.3 of the viewport keeps the target clear of the capsule.
  Future<void> revealForTap(WidgetTester tester, Finder finder) async {
    // No animation duration: a driven scroll would need pumped frames to
    // complete, and awaiting it deadlocks the test clock. Jump, then settle.
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.3);
    await tester.pumpAndSettle();
  }

  testWidgets('save dialog keeps only cause and confirmation', (tester) async {
    await pumpApp(tester);
    await selectComplaint(tester);

    final save = find.text('Сохранить в журнал');
    await revealForTap(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    // Cost and hours left the dialog: the keys stay in the model for older
    // records, the form is lean.
    expect(find.text('Стоимость, ₽'), findsNothing);
    expect(find.text('Часов работы'), findsNothing);
    expect(find.text('Подтверждённая причина'), findsOneWidget);
    expect(find.text('Чем подтверждено'), findsOneWidget);
    // Cancel / Save sit on the right, nothing else between the fields.
    expect(find.text('Отмена'), findsOneWidget);
    expect(find.text('Сохранить'), findsOneWidget);
    final cancel = tester.getTopRight(find.text('Отмена'));
    final saveTop = tester.getTopRight(find.text('Сохранить'));
    expect(saveTop.dy, cancel.dy);
    expect(saveTop.dx, greaterThan(cancel.dx));
    expect(tester.takeException(), isNull);

    // The record is still saved, with empty cost/hours.
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Стоимость, ₽'), findsNothing);
  });

  testWidgets('intake actions: primary full width, two equal halves', (
    tester,
  ) async {
    await pumpApp(tester);

    final primary = find.ancestor(
      of: find.text('Сохранить в журнал'),
      matching: find.byType(GlassSurfaceButton),
    );
    expect(primary, findsOneWidget);
    final primaryRect = tester.getRect(primary);
    // The primary action spans the whole form width.
    expect(primaryRect.width, greaterThan(300));

    final example = find
        .ancestor(
          of: find.text('Пример'),
          matching: find.byType(GlassSurfaceButton),
        )
        .first;
    final clear = find
        .ancestor(
          of: find.text('Очистить'),
          matching: find.byType(GlassSurfaceButton),
        )
        .first;
    final exampleRect = tester.getRect(example);
    final clearRect = tester.getRect(clear);
    // Two equal halves with one gap between them.
    expect((exampleRect.width - clearRect.width).abs(), lessThan(1));
    expect(clearRect.left - exampleRect.right, closeTo(8, 0.5));
    // The primary button is taller than the regular controls (44 + 8).
    expect(primaryRect.height, greaterThan(exampleRect.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('intake actions stay readable at 2.0x text scale', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(
      () => tester.platformDispatcher.clearTextScaleFactorTestValue(),
    );
    await pumpApp(tester);
    await selectComplaint(tester);

    for (final label in ['Сохранить в журнал', 'Пример', 'Очистить']) {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button, findsOneWidget, reason: label);
    }
    // Nothing overflowed or clipped while laying out the scaled buttons.
    expect(tester.takeException(), isNull);
  });
}
