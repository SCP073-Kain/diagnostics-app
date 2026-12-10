import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/act/intake_act_writer.dart';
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

  test('Redmi 9 charging case produces a structured act with conclusion', () {
    final intakeCase = IntakeCase(
      complaint: 'Не заряжается',
      model: 'Redmi 9',
      platform: 'Android',
      date: '2026-03-16',
      description: 'заряжает, если пошевелить кабель',
      answers: {
        for (final item in dataset.shared) item: 'нет',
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
    final evaluation = engine.evaluate(
      intakeCase.complaint,
      intakeCase.answers,
    );

    final act = generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: evaluation,
    );

    expect(act, contains('1. Данные'));
    expect(act, contains('Аппарат: Redmi 9.'));
    expect(act, contains('Платформа: Android.'));
    expect(
      act,
      contains('Со слов клиента: «заряжает, если пошевелить кабель».'),
    );
    expect(
      act,
      contains(
        'Видимых признаков вмешательства, влаги и повреждений не обнаружено.',
      ),
    );
    expect(act, contains('3. Результаты диагностики'));
    expect(act, contains('Характер тока на тестере: скачет'));
    expect(
      act,
      contains(
        'Наиболее вероятная причина: Разъём; относительная оценка около',
      ),
    );
    expect(act, contains('5. Подписи'));
    expect(act, isNot(contains(': да')));
    expect(act, isNot(contains(': нет')));
  });

  test('positive intake findings are summarized in natural language', () {
    final intakeCase = IntakeCase(
      complaint: 'Не заряжается',
      answers: {
        'Следы влаги': 'да',
        'Индикатор влаги сработал': 'да',
        'Корпус вздут или дисплей приподнят': 'да',
      },
    );
    final evaluation = engine.evaluate(
      intakeCase.complaint,
      intakeCase.answers,
    );

    final act = generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: evaluation,
    );

    expect(act, contains('Обнаружены следы влаги.'));
    expect(act, contains('Сработал индикатор влаги.'));
    expect(act, contains('Обнаружено вздутие аккумулятора'));
    expect(act, contains('возможны скрытые повреждения'));
    expect(act, contains('не оставлять аппарат на зарядке'));
    expect(act, contains('Не проверялись:'));
    expect(act, isNot(contains(': да')));
  });

  test('all negative inspection checks use the no-findings sentence', () {
    final intakeCase = IntakeCase(
      complaint: 'Не заряжается',
      answers: {for (final item in dataset.shared) item: 'нет'},
    );

    final act = generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: engine.evaluate(intakeCase.complaint, intakeCase.answers),
    );

    expect(
      act,
      contains(
        'Видимых признаков вмешательства, влаги и повреждений не обнаружено.',
      ),
    );
    expect(act, isNot(contains('Следы влаги: нет')));
  });

  test('unchecked intake checks are grouped rather than listed as answers', () {
    final intakeCase = IntakeCase(
      complaint: 'Не заряжается',
      answers: {'Ремонт ранее': 'нет'},
    );

    final act = generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: engine.evaluate(intakeCase.complaint, intakeCase.answers),
    );

    expect(act, contains('По проверенным пунктам отклонений не выявлено.'));
    expect(act, contains('Не проверялись:'));
    expect(act, contains('Следы влаги'));
    expect(act, isNot(contains('Ремонт ранее: нет')));
  });

  test('numeric measurements include units and natural-language results', () {
    final intakeCase = IntakeCase(
      complaint: 'Не включается',
      model: 'Test phone',
      answers: {
        'Характер тока на тестере': 'сразу в лимит зарядки',
        'Нагрев корпуса в одной зоне при зарядке': 'да',
        'Оставлен на исправной зарядке 30 минут и больше': 'да',
        'Напряжение на USB-тестере, В': 3.6,
      },
    );
    final evaluation = engine.evaluate(
      intakeCase.complaint,
      intakeCase.answers,
    );

    final act = generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: evaluation,
    );

    expect(act, contains('Напряжение на USB-тестере, В: 3,6 В'));
    expect(
      act,
      contains(
        'Нагрев корпуса в одной зоне при зарядке: положительный результат',
      ),
    );
    expect(act, contains('Наиболее вероятная причина:'));
    expect(act, isNot(contains(': да')));
    expect(act, isNot(contains(': нет')));
  });
}
