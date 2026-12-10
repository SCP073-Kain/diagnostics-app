import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
  });

  testWidgets('intake and navigation render the app screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(DiagnosticApp(dataset: dataset));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    expect(find.text('1. Аппарат и обращение'), findsOneWidget);
    expect(find.text('2. Осмотр при клиенте'), findsOneWidget);

    final putButton = find.text('Подставить В и А в проверки');
    await tester.ensureVisible(putButton);
    await tester.pump();
    await tester.tap(putButton);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Сначала выберите обращение клиента.'), findsOneWidget);

    final complaintChip = find.text('Не заряжается').first;
    await tester.ensureVisible(complaintChip);
    await tester.pump();
    await tester.tap(complaintChip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('3. Проверки: Не заряжается'), findsOneWidget);
    expect(find.textContaining('Для вывода нужно минимум'), findsOneWidget);

    final saveButton = find.text('Сохранить в журнал');
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Сохранить и подтвердить причину'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pump();

    await tester.tap(find.text('Статистика'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Точность Топ-1'), findsOneWidget);

    await tester.tap(find.text('О тестере'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Самопроверка правил'), findsOneWidget);
  });

  testWidgets('glass mode can be changed and persists locally', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(DiagnosticApp(dataset: dataset));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }

    await tester.tap(find.byIcon(Icons.blur_on));
    await tester.pumpAndSettle();
    expect(find.text('Жидкое стекло'), findsOneWidget);

    await tester.tap(find.text('Упрощённое'));
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('diag_liquid_glass_mode_v1'), 'simplified');
  });

  testWidgets('mobile navigation uses the glass tab bar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(DiagnosticApp(dataset: dataset));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('1. Аппарат и обращение').evaluate().isNotEmpty) break;
    }
    expect(find.byType(GlassTabBar), findsOneWidget);
    await tester.tap(find.text('Статистика').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Точность Топ-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
