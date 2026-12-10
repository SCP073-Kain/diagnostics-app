import 'dart:math' as math;

import '../engine/scoring_engine.dart';
import '../models/diagnostics.dart';
import '../models/intake_case.dart';

String generateIntakeAct({
  required IntakeCase intakeCase,
  required DiagnosticDataset dataset,
  Evaluation? evaluation,
}) {
  if (intakeCase.complaint.isEmpty) return '';

  final lines = <String>[
    'АКТ ПРИЁМКИ',
    '',
    '1. Данные',
    'Аппарат: ${intakeCase.model.isEmpty ? 'не указан' : intakeCase.model}.',
    'Платформа: ${intakeCase.platform.isEmpty ? 'не указана' : intakeCase.platform}.',
    'Дата приёма: ${intakeCase.date}.',
    'Обращение: ${intakeCase.complaint}.',
    if (intakeCase.description.isNotEmpty)
      'Со слов клиента: «${intakeCase.description}».',
  ];

  const extraLabels = {
    'client': 'Клиент',
    'phone': 'Телефон',
    'imei': 'IMEI / серийный номер',
    'lock': 'Сведения о блокировке',
    'kit': 'Комплектация',
    'look': 'Внешний вид',
    'prepay': 'Предоплата',
    'consent': 'Согласие на вскрытие',
  };
  for (final entry in extraLabels.entries) {
    final value = intakeCase.extra[entry.key]?.trim() ?? '';
    if (value.isNotEmpty) lines.add('${entry.value}: $value.');
  }
  if ((intakeCase.extra['lock'] ?? '').isEmpty) {
    if (intakeCase.platform == 'iOS') {
      lines.add('Данные Find My / Apple ID не уточнены.');
    } else if (intakeCase.platform == 'Android') {
      lines.add('Данные Google-аккаунта / FRP не уточнены.');
    }
  }

  final sharedYes = dataset.shared
      .where((label) => intakeCase.answers[label] == 'да')
      .toList(growable: false);
  final sharedNo = dataset.shared
      .where((label) => intakeCase.answers[label] == 'нет')
      .toList(growable: false);
  final sharedUnchecked = dataset.shared
      .where((label) => !_isKnown(intakeCase.answers[label], dataset))
      .toList(growable: false);

  lines
    ..add('')
    ..add('2. Осмотр при клиенте');
  if (sharedYes.isNotEmpty) {
    lines.addAll(sharedYes.map(_inspectionFinding));
  } else if (sharedUnchecked.isEmpty &&
      sharedNo.length == dataset.shared.length) {
    lines.add(
      'Видимых признаков вмешательства, влаги и повреждений не обнаружено.',
    );
  } else if (sharedNo.isNotEmpty) {
    lines.add('По проверенным пунктам отклонений не выявлено.');
  }
  if (sharedUnchecked.isNotEmpty) {
    lines.add('Не проверялись: ${sharedUnchecked.join('; ')}.');
  }

  final questions = dataset.scenarios[intakeCase.complaint]!.questions;
  final details = <String>[];
  for (final question in questions) {
    final value = intakeCase.answers[question.label];
    if (!_isKnown(value, dataset)) continue;
    final formattedValue = _formatAnswer(value, question);
    details.add('${question.label}: $formattedValue');
  }
  if (intakeCase.confirmed.isNotEmpty) {
    details.add('Подтверждённая причина: ${intakeCase.confirmed}');
  }
  if (intakeCase.basis.isNotEmpty) {
    details.add('Основание подтверждения: ${intakeCase.basis}');
  }
  if (details.isNotEmpty) {
    lines
      ..add('')
      ..add('3. Результаты диагностики')
      ..addAll(details.map((detail) => '• $detail'));
  }

  final warnings = <String>[];
  if (intakeCase.answers['Корпус вздут или дисплей приподнят'] == 'да') {
    warnings.add(
      'Обнаружено вздутие аккумулятора: не оставлять аппарат на зарядке; '
      'разборка связана с дополнительным риском.',
    );
  }
  if (intakeCase.answers['Следы влаги'] == 'да' ||
      intakeCase.answers['Индикатор влаги сработал'] == 'да') {
    warnings.add(
      'Зафиксированы признаки влаги: возможны скрытые повреждения; '
      'необходимость чистки и риск для сохранности данных следует обсудить '
      'с клиентом до вскрытия.',
    );
  }
  if (evaluation != null) {
    lines
      ..add('')
      ..add('4. Предварительное заключение и риски');
    if (evaluation.answered >= evaluation.minimum &&
        evaluation.ranked.first.score >= 4) {
      final totalWeight = evaluation.ranked.fold<double>(
        0,
        (sum, item) => sum + math.exp(item.score / 2),
      );
      final first = evaluation.ranked.first;
      final relativeShare = (math.exp(first.score / 2) / totalWeight * 100)
          .round();
      lines.add(
        'Наиболее вероятная причина: ${first.name}; '
        'относительная оценка около $relativeShare% '
        '(${_formatNumber(first.score)} ${_scoreWord(first.score)}).',
      );
      if (evaluation.ranked.length > 1) {
        final alternative = evaluation.ranked[1];
        if (alternative.score >= 4 && first.score - alternative.score < 3) {
          lines.add(
            'Также рассматривается причина: ${alternative.name} '
            '(${_formatNumber(alternative.score)} '
            '${_scoreWord(alternative.score)}).',
          );
        }
      }
    } else {
      lines.add(
        'Для предварительного заключения недостаточно данных: отмечено '
        '${evaluation.answered} из ${evaluation.minimum} необходимых проверок.',
      );
    }
    if (warnings.isNotEmpty) {
      lines.addAll(warnings);
    } else {
      lines.add('Дополнительные риски по отмеченным пунктам не выявлены.');
    }
  }

  lines
    ..add('')
    ..add('5. Подписи')
    ..add('Клиент: ____________________    Приёмщик: ____________________')
    ..add('Дата: ${intakeCase.date}.');
  return lines.join('\n');
}

bool _isKnown(Object? value, DiagnosticDataset dataset) =>
    value != null &&
    value != '' &&
    !(value is double && value.isNaN) &&
    !dataset.emptyValues.contains(value);

String _inspectionFinding(String label) => switch (label) {
  'Следы влаги' => 'Обнаружены следы влаги.',
  'Падение или удар' => 'Зафиксированы признаки падения или удара.',
  'Ремонт ранее' => 'Имеются сведения о предыдущем ремонте.',
  'После обновления или сброса' =>
    'Неисправность появилась после обновления или сброса.',
  'Индикатор влаги сработал' => 'Сработал индикатор влаги.',
  'Корпус вздут или дисплей приподнят' =>
    'Обнаружено вздутие аккумулятора или приподнятие дисплея.',
  'Рама или корпус деформированы' => 'Обнаружена деформация рамы или корпуса.',
  'Следы вскрытия или неродные детали' =>
    'Обнаружены следы вскрытия или неоригинальные детали.',
  _ => 'Отмечено: $label.',
};

String _formatAnswer(Object value, DiagnosticQuestion question) {
  if (value == 'да') return 'положительный результат';
  if (value == 'нет') return 'отрицательный результат';
  if (value is num) {
    final unit = switch (question.kind) {
      'v' => ' В',
      'a' => ' А',
      _ => '',
    };
    return '${_formatNumber(value)}$unit';
  }
  return value.toString();
}

String _formatNumber(num value) =>
    value.toString().replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');

String _scoreWord(num score) {
  if (score % 1 != 0) return 'балла';
  final whole = score.toInt().abs();
  final lastTwo = whole % 100;
  if (lastTwo >= 11 && lastTwo <= 14) return 'баллов';
  return switch (whole % 10) {
    1 => 'балл',
    2 || 3 || 4 => 'балла',
    _ => 'баллов',
  };
}
