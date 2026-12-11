import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/act/intake_act_writer.dart';
import 'package:phone_intake_flutter/engine/scoring_engine.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/models/intake_case.dart';

/// Prints ready-to-use act texts for five typical check combinations.
///
/// Run with `flutter test test/act_examples_test.dart` to see the texts; the
/// assertions double as a regression guard for the wording.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DiagnosticDataset dataset;
  late ScoringEngine engine;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    engine = ScoringEngine(dataset);
  });

  String actFor(IntakeCase intakeCase) {
    final evaluation = engine.evaluate(
      intakeCase.complaint,
      intakeCase.answers,
    );
    return generateIntakeAct(
      intakeCase: intakeCase,
      dataset: dataset,
      evaluation: evaluation,
    );
  }

  void printAct(String title, String text) {
    // ignore: avoid_print
    print('\n===== $title =====\n$text\n');
  }

  test('example 1: charging port, no inspection findings', () {
    final intakeCase = IntakeCase(
      complaint: 'Не заряжается',
      model: 'Redmi 9',
      platform: 'Android',
      date: '2026-03-16',
      description: 'заряжает, если пошевелить кабель',
      extra: {'client': 'Иванов И. И.', 'phone': '+7 900 000-00-00'},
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
    final act = actFor(intakeCase);
    printAct('Не заряжается, Redmi 9', act);
    expect(act, contains('Видимых признаков вмешательства'));
    expect(act, contains('Наиболее вероятная причина'));
  });

  test('example 2: liquid damage with warnings', () {
    final intakeCase = IntakeCase(
      complaint: 'Залитие',
      model: 'Galaxy A35',
      platform: 'Android',
      date: '2026-03-17',
      description: 'уронил в воду, включается через раз',
      answers: {
        'Следы влаги': 'да',
        'Индикатор влаги сработал': 'да',
        'Корпус вздут или дисплей приподнят': 'да',
        'Была солёная или сладкая жидкость': 'да',
        'Прошло более 24 часов до обращения': 'да',
        'Включали или заряжали после залития': 'да',
        'Аппарат включается': 'да',
        'Дисплей с пятнами или полосами': 'нет',
        'Зарядка работает': 'да',
        'Нагрев без нагрузки': 'нет',
        'Звук или микрофон не работают': 'нет',
      },
    );
    final act = actFor(intakeCase);
    printAct('Залитие, Galaxy A35', act);
    expect(act, contains('Обнаружены следы влаги'));
    expect(act, contains('не оставлять аппарат на зарядке'));
  });

  test('example 3: not enough measurements for a conclusion', () {
    final intakeCase = IntakeCase(
      complaint: 'Не включается',
      model: 'iPhone 12',
      platform: 'iOS',
      date: '2026-03-18',
      answers: {
        'Кнопка питания нажимается нормально': 'да',
        'Вибрация или звук при включении': 'нет',
      },
    );
    final act = actFor(intakeCase);
    printAct('Не включается, iPhone 12 (мало данных)', act);
    expect(act, contains('недостаточно данных'));
  });

  test('example 4: touch issue, all inspection checks negative', () {
    final intakeCase = IntakeCase(
      complaint: 'Сенсор',
      model: 'Redmi 13C',
      platform: 'Android',
      date: '2026-03-19',
      description: 'полоса экрана не реагирует',
      answers: {
        for (final item in dataset.shared) item: 'нет',
        'Трещины или удар по дисплею': 'нет',
        'Тач не реагирует в части экрана': 'да',
        'Ложные нажатия сами по себе': 'нет',
        'Проблема только при зарядке': 'нет',
        'Без защитного стекла или плёнки лучше': 'нет',
        'После протирки экрана лучше': 'нет',
        'Тач работает в безопасном режиме': 'да',
        'Тач работает в recovery или загрузчике': 'да',
        'Тач пропадает при нагреве или изгибе корпуса': 'нет',
      },
    );
    final act = actFor(intakeCase);
    printAct('Сенсор, Redmi 13C', act);
    expect(
      act,
      contains(
        'Видимых признаков вмешательства, влаги и повреждений не обнаружено.',
      ),
    );
  });

  test('example 5: unchecked inspection points are grouped', () {
    final intakeCase = IntakeCase(
      complaint: 'Дисплей и изображение',
      model: 'iPhone 11',
      platform: 'iOS',
      date: '2026-03-20',
      description: 'полосы по всему экрану после падения',
      answers: {
        'Падение или удар': 'да',
        'Следы влаги': 'нет',
        'Вертикальные или горизонтальные полосы': 'да',
        'Полосы меняются при нажатии на раму или изгибе': 'да',
        'Экран чёрный но телефон живой': 'нет',
        'Изображение видно при свете фонаря': 'нет',
        'Мерцание на низкой яркости': 'нет',
        'Дефект виден в загрузчике или recovery': 'да',
        'Дефект появляется при нагреве': 'нет',
        'Трещины или следы удара на дисплее': 'нет',
      },
    );
    final act = actFor(intakeCase);
    printAct('Дисплей, iPhone 11', act);
    expect(act, contains('Зафиксированы признаки падения'));
    expect(act, contains('Не проверялись:'));
    expect(act, isNot(contains(': да')));
    expect(act, isNot(contains(': нет')));
  });
}
