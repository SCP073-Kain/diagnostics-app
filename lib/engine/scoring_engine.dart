import 'dart:math' as math;

import '../models/diagnostics.dart';
import '../models/intake_case.dart';

class Calibration {
  const Calibration({
    required this.all,
    required this.model,
    required this.count,
    required this.modelCount,
  });

  final Map<String, int> all;
  final Map<String, int> model;
  final int count;
  final int modelCount;
}

class RankedHypothesis {
  const RankedHypothesis({
    required this.name,
    required this.score,
    required this.reasons,
  });

  final String name;
  final double score;
  final List<ScoreReason> reasons;
}

class ScoreReason {
  const ScoreReason(this.points, this.text, {this.calibration});

  final double points;

  /// Rule text from the dataset, or an English fallback for logs.
  ///
  /// When [calibration] is set the text is generated, so the UI renders it
  /// from the numbers instead of translating this string.
  final String text;

  /// Numbers behind the practice-frequency correction, if this reason is one.
  final CalibrationReason? calibration;
}

/// The "practice frequency" correction shown as the first reason.
class CalibrationReason {
  const CalibrationReason({required this.startPercent, this.currentPercent});

  final int startPercent;

  /// Posterior after the journal, or `null` when there are no cases yet.
  final int? currentPercent;
}

class Evaluation {
  const Evaluation({
    required this.scenario,
    required this.ranked,
    required this.answered,
    required this.total,
    this.minimum = 4,
  });

  final DiagnosticScenario scenario;
  final List<RankedHypothesis> ranked;
  final int answered;
  final int total;
  final int minimum;
}

class ScoringEngine {
  ScoringEngine(this.dataset);

  final DiagnosticDataset dataset;

  /// Compiled rule conditions and extracted condition keys.
  ///
  /// The engine runs on every rebuild, and compiling a condition means several
  /// regular expressions per rule. The condition text is immutable, so the
  /// compiled closures are cached once per engine instance.
  final Map<String, bool Function(Map<String, dynamic>)> _conditionCache = {};
  final Map<String, Set<String>> _keysCache = {};

  Calibration calibFor(
    String complaint,
    String model,
    Iterable<IntakeCase> cases, {
    String? excludeId,
  }) {
    final all = <String, int>{};
    final byModel = <String, int>{};
    var count = 0;
    var modelCount = 0;
    final normalizedModel = _normalizeModel(model);
    for (final intakeCase in cases) {
      if (intakeCase.complaint != complaint ||
          intakeCase.confirmed.isEmpty ||
          intakeCase.confirmed == 'Другое' ||
          intakeCase.id == excludeId) {
        continue;
      }
      all.update(intakeCase.confirmed, (value) => value + 1, ifAbsent: () => 1);
      count++;
      if (normalizedModel.isNotEmpty &&
          _normalizeModel(intakeCase.model) == normalizedModel) {
        byModel.update(
          intakeCase.confirmed,
          (value) => value + 1,
          ifAbsent: () => 1,
        );
        modelCount++;
      }
    }
    return Calibration(
      all: all,
      model: byModel,
      count: count,
      modelCount: modelCount,
    );
  }

  Evaluation evaluate(
    String complaint,
    Map<String, dynamic> answers, [
    Calibration? calibration,
  ]) {
    final scenario = dataset.scenarios[complaint];
    if (scenario == null) {
      throw ArgumentError.value(complaint, 'complaint', 'Unknown scenario');
    }
    final scores = {for (final h in scenario.hypotheses) h.name: 0.0};
    final reasons = {
      for (final h in scenario.hypotheses) h.name: <ScoreReason>[],
    };
    for (final rule in scenario.rules) {
      if (!compileCond(rule.condition)(answers)) continue;
      for (final entry in rule.points.entries) {
        if (scores.containsKey(entry.key)) {
          scores[entry.key] = scores[entry.key]! + entry.value;
          reasons[entry.key]!.add(
            ScoreReason(entry.value.toDouble(), rule.text),
          );
        }
      }
    }

    final totalPrior = scenario.hypotheses.fold<double>(
      0,
      (sum, h) => sum + h.prior,
    );
    final weightedCases = calibration == null
        ? 0
        : calibration.count +
              (dataset.modelWeight - 1) * calibration.modelCount;
    for (final hypothesis in scenario.hypotheses) {
      final prior = hypothesis.prior / totalPrior;
      final observed = calibration == null
          ? 0
          : (calibration.all[hypothesis.name] ?? 0) +
                (dataset.modelWeight - 1) *
                    (calibration.model[hypothesis.name] ?? 0);
      final posterior =
          (dataset.alpha * prior + observed) / (dataset.alpha + weightedCases);
      final rawAdjustment =
          dataset.k * math.log(posterior * scenario.hypotheses.length) * 10;
      final adjustment = (rawAdjustment + 0.5).floor() / 10;
      scores[hypothesis.name] = scores[hypothesis.name]! + adjustment;
      final startPercent = (prior * 100).round();
      final currentPercent = weightedCases > 0
          ? (posterior * 100).round()
          : null;
      final calibrationText = currentPercent != null
          ? 'practice frequency: prior $startPercent% -> with the journal '
                '$currentPercent%'
          : 'practice frequency: prior estimate $startPercent%';
      reasons[hypothesis.name]!.insert(
        0,
        ScoreReason(
          adjustment,
          calibrationText,
          calibration: CalibrationReason(
            startPercent: startPercent,
            currentPercent: currentPercent,
          ),
        ),
      );
    }

    final hypothesisOrder = {
      for (var index = 0; index < scenario.hypotheses.length; index++)
        scenario.hypotheses[index].name: index,
    };
    final ranked =
        scenario.hypotheses
            .map(
              (hypothesis) => RankedHypothesis(
                name: hypothesis.name,
                score: scores[hypothesis.name]!,
                reasons: List.unmodifiable(reasons[hypothesis.name]!),
              ),
            )
            .toList()
          ..sort((a, b) {
            final scoreOrder = b.score.compareTo(a.score);
            return scoreOrder != 0
                ? scoreOrder
                : hypothesisOrder[a.name]!.compareTo(hypothesisOrder[b.name]!);
          });
    final answered = scenario.questions
        .where((question) => isKnown(answers[question.label]))
        .length;
    return Evaluation(
      scenario: scenario,
      ranked: List.unmodifiable(ranked),
      answered: answered,
      total: scenario.questions.length,
    );
  }

  List<String> suggestNextChecks(
    DiagnosticScenario scenario,
    Map<String, dynamic> answers,
    List<RankedHypothesis> ranked,
  ) {
    final topNames = ranked.take(3).map((item) => item.name).toSet();
    final weights = <String, int>{};
    for (final rule in scenario.rules) {
      final relevantPoints = rule.points.entries
          .where((entry) => topNames.contains(entry.key))
          .fold<int>(0, (sum, entry) => sum + entry.value.abs());
      if (relevantPoints == 0) continue;
      for (final key in _extractKeys(rule.condition)) {
        if (!isKnown(answers[key]) && !dataset.shared.contains(key)) {
          weights.update(
            key,
            (value) => value + relevantPoints,
            ifAbsent: () => relevantPoints,
          );
        }
      }
    }
    final entries = weights.entries.toList();
    final keyOrder = {
      for (var index = 0; index < entries.length; index++)
        entries[index].key: index,
    };
    entries.sort((a, b) {
      final weightOrder = b.value.compareTo(a.value);
      return weightOrder != 0
          ? weightOrder
          : keyOrder[a.key]!.compareTo(keyOrder[b.key]!);
    });
    return entries.take(3).map((entry) => entry.key).toList();
  }

  bool isKnown(Object? value) =>
      value != null &&
      value != '' &&
      !(value is double && value.isNaN) &&
      !dataset.emptyValues.contains(value);

  bool Function(Map<String, dynamic>) compileCond(String condition) =>
      _conditionCache[condition] ??= _compileCond(condition);

  bool Function(Map<String, dynamic>) _compileCond(String condition) {
    final alternatives = condition
        .split(' И ')
        .map((andGroup) {
          return andGroup
              .split(' ИЛИ ')
              .map(_compileTerm)
              .toList(growable: false);
        })
        .toList(growable: false);
    return (answers) =>
        alternatives.every((orGroup) => orGroup.any((test) => test(answers)));
  }

  bool Function(Map<String, dynamic>) _compileTerm(String term) {
    final match = RegExp(r'^(.+?)(<=|>=|=|<|>)(.+)$').firstMatch(term.trim());
    if (match == null) {
      throw FormatException('Invalid condition term: $term');
    }
    final key = match.group(1)!.trim();
    final operator = match.group(2)!;
    final expected = match.group(3)!.trim();
    if (operator == '=') {
      return (answers) => answers[key] == expected;
    }
    final threshold = double.tryParse(expected);
    if (threshold == null) {
      throw FormatException('Expected a number in condition: $term');
    }
    return (answers) {
      final actual = answers[key];
      if (actual is! num || actual.isNaN) return false;
      final number = actual.toDouble();
      return switch (operator) {
        '<' => number < threshold,
        '<=' => number <= threshold,
        '>' => number > threshold,
        '>=' => number >= threshold,
        _ => false,
      };
    };
  }

  Set<String> _extractKeys(String condition) =>
      _keysCache[condition] ??= _parseKeys(condition);

  Set<String> _parseKeys(String condition) => condition
      .split(' И ')
      .expand((group) => group.split(' ИЛИ '))
      .map((term) {
        final match = RegExp(r'^(.+?)(<=|>=|=|<|>)(.+)$')
            .firstMatch(term.trim());
        if (match == null) {
          throw FormatException('Invalid condition term: $term');
        }
        return match.group(1)!.trim();
      })
      .toSet();

  String _normalizeModel(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[\s\-_.]+'), '');
}
