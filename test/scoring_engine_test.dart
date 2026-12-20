import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/engine/scoring_engine.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/models/intake_case.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DiagnosticDataset dataset;
  late ScoringEngine engine;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    engine = ScoringEngine(dataset);
  });

  test('Redmi 9 charging example ranks the connector first', () {
    final example = IntakeCase(
      complaint: 'Не заряжается',
      model: 'Redmi 9',
      description: 'заряжает, если пошевелить кабель',
      answers: {
        'Мусор или окисление в разъёме': 'да',
        'Штекер не садится до конца': 'да',
        'Зависит от положения кабеля': 'да',
        'Работает в одной ориентации штекера': 'да',
        'С другим кабелем и БП то же': 'да',
        'Беспроводная зарядка работает': 'да',
        'Определяется на ПК': 'нет',
        'Характер тока на тестере': 'скачет',
      },
    );
    final result = engine.evaluate(example.complaint, example.answers);

    expect(example.model, 'Redmi 9');
    expect(result.ranked.first.name, 'Разъём');
    expect(result.ranked.first.score, 19.6);
    expect(result.answered, 8);
  });

  test('no-power USB measurements rank a short or leakage first', () {
    final result = engine.evaluate('Не включается', {
      'Характер тока на тестере': 'сразу в лимит зарядки',
      'Нагрев корпуса в одной зоне при зарядке': 'да',
      'Оставлен на исправной зарядке 30 минут и больше': 'да',
      'Напряжение на USB-тестере, В': 3.6,
    });

    expect(result.ranked.first.name, 'КЗ или утечка');
    expect(result.ranked.first.score, 11.7);
  });

  test('touchscreen issue limited to charging ranks charging interference', () {
    final result = engine.evaluate('Сенсор', {
      'Ложные нажатия сами по себе': 'да',
      'Проблема только при зарядке': 'да',
      'Тач работает в recovery или загрузчике': 'да',
      'Трещины или удар по дисплею': 'нет',
    });

    expect(result.ranked.first.name, 'Помеха от зарядки');
    expect(result.ranked.first.score, 5.5);
  });

  test('salty liquid ranks board corrosion first', () {
    final result = engine.evaluate('Залитие', {
      'Была солёная или сладкая жидкость': 'да',
      'Прошло более 24 часов до обращения': 'да',
      'Включали или заряжали после залития': 'да',
      'Индикатор влаги сработал': 'да',
    });

    expect(result.ranked.first.name, 'Коррозия платы');
    expect(result.ranked.first.score, 11.9);
  });

  test(
    'USB data troubleshooting ranks the cable first when another cable works',
    () {
      final result = engine.evaluate('Нет данных по USB', {
        'Другой кабель с данными не помог': 'нет',
        'Телефон заряжается от этого кабеля': 'да',
        'На другом ПК то же': 'да',
        'Выбран режим передачи файлов': 'да',
      });

      expect(result.ranked.first.name, 'Кабель');
      expect(result.ranked.first.score, 7.6);
    },
  );

  test('conditions retain HTML AND/OR grouping and numeric comparisons', () {
    final condition = engine.compileCond(
      'A=да И B=да ИЛИ C=да И Напряжение<4.5',
    );

    expect(
      condition({'A': 'да', 'B': 'нет', 'C': 'да', 'Напряжение': 4.4}),
      isTrue,
    );
    expect(
      condition({'A': 'нет', 'B': 'да', 'C': 'да', 'Напряжение': 4.4}),
      isFalse,
    );
    expect(
      condition({'A': 'да', 'B': 'нет', 'C': 'да', 'Напряжение': 4.5}),
      isFalse,
    );
    expect(
      condition({'A': 'да', 'B': 'да', 'C': 'нет', 'Напряжение': '4.4'}),
      isFalse,
    );
  });
}
