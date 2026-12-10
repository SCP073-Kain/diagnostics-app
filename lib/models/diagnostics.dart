import 'dart:convert';

import 'package:flutter/services.dart';

class DiagnosticDataset {
  const DiagnosticDataset({
    required this.alpha,
    required this.k,
    required this.modelWeight,
    required this.emptyValues,
    required this.models,
    required this.shared,
    required this.scenarios,
  });

  final double alpha;
  final double k;
  final double modelWeight;
  final List<String> emptyValues;
  final List<String> models;
  final List<String> shared;
  final Map<String, DiagnosticScenario> scenarios;

  static Future<DiagnosticDataset> load() async {
    final raw = await rootBundle.loadString('assets/data/diagnostics.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final rawScenarios = json['scenarios'] as Map<String, dynamic>;
    return DiagnosticDataset(
      alpha: (json['alpha'] as num).toDouble(),
      k: (json['k'] as num).toDouble(),
      modelWeight: (json['modelWeight'] as num).toDouble(),
      emptyValues: List<String>.from(json['emptyValues'] as List),
      models: List<String>.from(json['models'] as List),
      shared: List<String>.from(json['shared'] as List),
      scenarios: rawScenarios.map(
        (name, value) => MapEntry(
          name,
          DiagnosticScenario.fromJson(
            name,
            Map<String, dynamic>.from(value as Map),
          ),
        ),
      ),
    );
  }
}

class DiagnosticScenario {
  const DiagnosticScenario({
    required this.name,
    required this.icon,
    required this.hypotheses,
    required this.questions,
    required this.rules,
  });

  final String name;
  final String icon;
  final List<Hypothesis> hypotheses;
  final List<DiagnosticQuestion> questions;
  final List<DiagnosticRule> rules;

  factory DiagnosticScenario.fromJson(
    String name,
    Map<String, dynamic> json,
  ) {
    final rawRules = json['R'] as List;
    return DiagnosticScenario(
      name: name,
      icon: json['icon'] as String,
      hypotheses: (json['H'] as List)
          .map((item) => Hypothesis.fromJson(item as List))
          .toList(growable: false),
      questions: (json['F'] as List)
          .map((item) => DiagnosticQuestion.fromJson(item as List))
          .toList(growable: false),
      rules: rawRules
          .map((item) => DiagnosticRule.fromJson(item as List))
          .toList(growable: false),
    );
  }

  Map<String, Hypothesis> get hypothesisByName => {
        for (final hypothesis in hypotheses) hypothesis.name: hypothesis,
      };
}

class Hypothesis {
  const Hypothesis({
    required this.name,
    required this.prior,
    required this.next,
  });

  final String name;
  final double prior;
  final String next;

  factory Hypothesis.fromJson(List json) => Hypothesis(
        name: json[0] as String,
        prior: (json[1] as num).toDouble(),
        next: json[2] as String,
      );
}

class DiagnosticQuestion {
  const DiagnosticQuestion({required this.label, required this.kind});

  final String label;
  final Object kind;

  factory DiagnosticQuestion.fromJson(List json) =>
      DiagnosticQuestion(label: json[0] as String, kind: json[1]);

  bool get isBoolean => kind == 't';
  bool get isNumeric => const {'n', 'v', 'a'}.contains(kind);
  List<String> get choices =>
      kind is List ? List<String>.from(kind as List) : const [];
}

class DiagnosticRule {
  const DiagnosticRule({
    required this.points,
    required this.text,
    required this.condition,
  });

  final Map<String, int> points;
  final String text;
  final String condition;

  factory DiagnosticRule.fromJson(List json) {
    final rawPoints = json[0] as String;
    final points = <String, int>{};
    for (final entry in rawPoints.split(',')) {
      final separator = entry.lastIndexOf(':');
      if (separator <= 0) {
        throw FormatException('Invalid score entry: $entry');
      }
      points[entry.substring(0, separator)] =
          int.parse(entry.substring(separator + 1));
    }
    return DiagnosticRule(
      points: points,
      text: json[1] as String,
      condition: json[2] as String,
    );
  }
}
