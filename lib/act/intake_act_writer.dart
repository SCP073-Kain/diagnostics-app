import 'dart:math' as math;

import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../engine/scoring_engine.dart';
import '../l10n/app_localizations.dart';
import '../l10n/dataset_text.dart';
import '../models/diagnostics.dart';
import '../models/intake_case.dart';

/// Builds the intake act text.
///
/// The document follows the interface language by default: [localizations] and
/// [datasetText] are passed in by the app, while the defaults keep the Russian
/// output for callers that have no localization context (tests, exports of old
/// records). Only the *text* is localized; the stored record keeps canonical
/// dataset keys.
String generateIntakeAct({
  required IntakeCase intakeCase,
  required DiagnosticDataset dataset,
  Evaluation? evaluation,
  AppLocalizations? localizations,
  DatasetText datasetText = DatasetText.russian,
  String localeName = 'ru',
}) {
  if (intakeCase.complaint.isEmpty) return '';

  final l10n = localizations ?? lookupAppLocalizations(const Locale('ru'));
  final isRussian = localeName.startsWith('ru');
  String text(String canonical) => datasetText(canonical);
  String number(num value) => _formatNumber(value, localeName);
  String points(num value) => l10n.pointsShort(number(value));

  final lines = <String>[
    l10n.actTitle,
    '',
    l10n.actSectionData,
    l10n.actDevice(
      intakeCase.model.isEmpty ? l10n.actNotSpecifiedM : intakeCase.model,
    ),
    l10n.actPlatform(
      intakeCase.platform.isEmpty
          ? l10n.actNotSpecifiedF
          : text(intakeCase.platform),
    ),
    l10n.actDateLine(intakeCase.date),
    l10n.actComplaint(text(intakeCase.complaint)),
    if (intakeCase.description.isNotEmpty)
      l10n.actClientWords(intakeCase.description),
  ];

  final extraLabels = <String, String>{
    'client': l10n.fieldClient,
    'phone': l10n.fieldPhone,
    'imei': l10n.fieldImei,
    'lock': l10n.actExtraLock,
    'kit': l10n.fieldKit,
    'look': l10n.fieldLook,
    'prepay': l10n.fieldPrepay,
    'consent': l10n.fieldConsent,
  };
  for (final entry in extraLabels.entries) {
    final value = intakeCase.extra[entry.key]?.trim() ?? '';
    if (value.isNotEmpty) {
      lines.add('${entry.value}: ${_withPeriod(_localizedExtra(entry.key, value, l10n))}');
    }
  }
  if ((intakeCase.extra['lock'] ?? '').isEmpty) {
    if (intakeCase.platform == 'iOS') {
      lines.add(l10n.actFindMyUnknown);
    } else if (intakeCase.platform == 'Android') {
      lines.add(l10n.actFrfUnknown);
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
    ..add(l10n.actSectionInspection);
  if (sharedYes.isNotEmpty) {
    lines.addAll(sharedYes.map((label) => _inspectionFinding(label, l10n, text)));
  } else if (sharedUnchecked.isEmpty &&
      sharedNo.length == dataset.shared.length) {
    lines.add(l10n.actNoVisibleDamage);
  } else if (sharedNo.isNotEmpty) {
    lines.add(l10n.actNoDeviations);
  }
  if (sharedUnchecked.isNotEmpty) {
    lines.add(
      l10n.actUnchecked(sharedUnchecked.map(text).join('; ')),
    );
  }

  final questions = dataset.scenarios[intakeCase.complaint]!.questions;
  // Points already described in section 2 are not repeated in section 3.
  final reportedInspection = sharedYes.toSet();
  final findings = <String>[];
  final measurements = <String>[];
  var negativeCount = 0;
  for (final question in questions) {
    final value = intakeCase.answers[question.label];
    if (!_isKnown(value, dataset)) continue;
    if (value == 'да') {
      if (reportedInspection.contains(question.label)) continue;
      findings.add(
        isRussian
            ? _lowerFirst(text(question.label))
            : text(question.label),
      );
    } else if (value == 'нет') {
      negativeCount++;
    } else {
      measurements.add(_measurement(question, value, text, number, isRussian, l10n));
    }
  }
  final details = <String>[
    if (findings.isNotEmpty) l10n.actFindings(findings.join('; ')),
    if (measurements.isNotEmpty)
      l10n.actMeasurements(measurements.join('; ')),
    if (negativeCount > 0) _negativeSentence(negativeCount, l10n),
    if (intakeCase.confirmed.isNotEmpty)
      l10n.actConfirmed(
        intakeCase.confirmed == 'Другое'
            ? l10n.other
            : text(intakeCase.confirmed),
      ),
    if (intakeCase.basis.isNotEmpty) l10n.actBasis(intakeCase.basis),
  ];
  if (details.isNotEmpty) {
    lines
      ..add('')
      ..add(l10n.actSectionResults)
      ..addAll(details.map((detail) => '• $detail'));
  }

  final warnings = <String>[];
  if (intakeCase.answers['Корпус вздут или дисплей приподнят'] == 'да') {
    warnings.add(l10n.actWarningBattery);
  }
  if (intakeCase.answers['Следы влаги'] == 'да' ||
      intakeCase.answers['Индикатор влаги сработал'] == 'да') {
    warnings.add(l10n.actWarningMoisture);
  }
  if (evaluation != null) {
    lines
      ..add('')
      ..add(l10n.actSectionConclusion);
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
        l10n.actLikelyCause(
          text(first.name),
          relativeShare,
          points(first.score),
        ),
      );
      if (evaluation.ranked.length > 1) {
        final alternative = evaluation.ranked[1];
        if (alternative.score >= 4 && first.score - alternative.score < 3) {
          lines.add(
            l10n.actAlsoConsidered(
              text(alternative.name),
              points(alternative.score),
            ),
          );
        }
      }
    } else {
      lines.add(
        l10n.actNotEnoughData(evaluation.answered, evaluation.minimum),
      );
    }
    if (warnings.isNotEmpty) {
      lines.addAll(warnings);
    } else {
      lines.add(l10n.actNoExtraRisks);
    }
  }

  lines
    ..add('')
    ..add(l10n.actSectionSignatures)
    ..add(l10n.actSignatures)
    ..add(l10n.actSignatureDate(intakeCase.date));
  return lines.join('\n');
}

bool _isKnown(Object? value, DiagnosticDataset dataset) =>
    value != null &&
    value != '' &&
    !(value is double && value.isNaN) &&
    !dataset.emptyValues.contains(value);

/// Localized value of an extra field (the consent field stores a canonical
/// Russian phrase).
String _localizedExtra(String key, String value, AppLocalizations l10n) {
  if (key != 'consent') return value;
  return switch (value) {
    'Согласие на вскрытие получено' => l10n.consentGranted,
    'Клиент отказался от вскрытия' => l10n.consentRefused,
    _ => value,
  };
}

String _inspectionFinding(
  String label,
  AppLocalizations l10n,
  String Function(String) text,
) => switch (label) {
  'Следы влаги' => l10n.actFindingMoisture,
  'Падение или удар' => l10n.actFindingDrop,
  'Ремонт ранее' => l10n.actFindingPreviousRepair,
  'После обновления или сброса' => l10n.actFindingAfterUpdate,
  'Индикатор влаги сработал' => l10n.actFindingMoistureIndicator,
  'Корпус вздут или дисплей приподнят' => l10n.actFindingSwollen,
  'Рама или корпус деформированы' => l10n.actFindingDeformed,
  'Следы вскрытия или неродные детали' => l10n.actFindingOpened,
  _ => l10n.actFindingGeneric(text(label)),
};

/// Formats one measurement or choice as a readable `label — value` phrase.
String _measurement(
  DiagnosticQuestion question,
  Object value,
  String Function(String) text,
  String Function(num) number,
  bool isRussian,
  AppLocalizations l10n,
) {
  var label = text(question.label);
  var unit = switch (question.kind) {
    'v' => ' ${l10n.unitVolt}',
    'a' => ' ${l10n.unitAmp}',
    _ => '',
  };
  // Some labels already carry the unit ("Напряжение на USB-тестере, В").
  final unitMatch = RegExp(r',\s*(В|V|А|A|%|мА|mA|мВ|mV)$').firstMatch(label);
  if (unitMatch != null) {
    unit = ' ${unitMatch.group(1)}';
    label = label.substring(0, unitMatch.start);
  }
  final phrase = isRussian ? _lowerFirst(label) : label;
  if (value is num) return '$phrase — ${number(value)}$unit';
  return '$phrase — ${text(value.toString())}';
}

/// Builds the "no deviations" sentence with the right plural form.
String _negativeSentence(int count, AppLocalizations l10n) => count == 1
    ? l10n.actNegativeOne
    : l10n.actNegativeMany(count);

/// Adds a closing period unless the value already ends with punctuation.
String _withPeriod(String value) {
  const endings = ['.', '!', '?', '…'];
  return endings.any(value.endsWith) ? value : '$value.';
}

/// Lower-cases the first letter so a Russian question label reads as a
/// statement ("Зависит от положения кабеля" → "зависит от положения кабеля").
///
/// English labels are used as they are: lower-casing would break proper nouns.
String _lowerFirst(String value) {
  if (value.isEmpty) return value;
  final first = value[0];
  final lower = first.toLowerCase();
  if (first == lower) return value;
  return '$lower${value.substring(1)}';
}

/// Locale-aware number formatting (decimal comma in Russian).
String _formatNumber(num value, String localeName) {
  final format = intl.NumberFormat.decimalPattern(localeName);
  format.maximumFractionDigits = value is int || value % 1 == 0 ? 0 : 1;
  return format.format(value);
}
