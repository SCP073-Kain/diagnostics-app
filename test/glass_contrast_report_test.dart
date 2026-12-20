import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';

/// Contrast table of the visual regression report
/// (`scripts/visual-regression.sh`, skill `visual-regression`).
///
/// For every glass mode x theme it writes `build/regression/contrast.md` and
/// `contrast.json` with the WCAG contrast of the pairs that carry text or a
/// boundary, and fails when an enforced pair drops below its threshold:
/// text >= 4.5:1, borders >= 3:1. Informational pairs are listed for review
/// but never fail the test.
///
/// Colours are resolved from the same tokens the widgets use
/// (`GlassTokens`, `AppTokens`), and a translucent fill is composed over its
/// backdrop the way the renderer composites it. The shader refraction and the
/// sheen gradient are not modelled; the screenshots in
/// `docs/regression/current/` are the visual check for those.
void main() {
  test('contrast report: every enforced pair meets its threshold', () {
    final report = ContrastReport.build();
    final dir = Directory('build/regression')..createSync(recursive: true);
    File('${dir.path}/contrast.md').writeAsStringSync(report.markdown);
    File('${dir.path}/contrast.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report.json),
    );

    final failed = report.pairs.where((pair) => pair.enforced && !pair.ok);
    expect(
      failed,
      isEmpty,
      reason:
          'Enforced contrast pairs below threshold:\n'
          '${failed.map((pair) => '  ${pair.row}').join('\n')}',
    );
  });
}

/// What a pair is used for; it selects the threshold.
enum PairKind {
  text('текст', 4.5),
  border('граница', 3.0),
  // Decorative by design: reported for reference, never judged.
  highlight('блик', null);

  const PairKind(this.label, this.threshold);

  final String label;
  final double? threshold;
}

/// Where a surface sits; it selects the backdrop a translucent fill composes
/// over.
enum SurfaceContext {
  /// Bottom bar, sidebar and sheets: glass directly on the page backdrop.
  page('на странице'),

  /// Dialogs: the modal scrim darkens the page under the glass.
  scrim('под затемнением'),

  /// Small controls (chips, segments): the lighter fill on a card.
  card('на карточке');

  const SurfaceContext(this.label);

  final String label;
}

class ContrastPair {
  const ContrastPair({
    this.mode,
    required this.theme,
    required this.context,
    required this.name,
    required this.kind,
    required this.foreground,
    required this.background,
    this.enforced = false,
    this.minOverride,
  });

  final String? mode;
  final String theme;
  final SurfaceContext context;
  final String name;
  final PairKind kind;
  final Color foreground;
  final Color background;
  final bool enforced;

  /// Replaces the kind's threshold when a pair is dimmed on purpose.
  final double? minOverride;

  double? get min => minOverride ?? kind.threshold;
  double get ratio => contrastRatio(foreground, background);
  bool get ok {
    final threshold = min;
    return threshold == null || ratio >= threshold;
  }

  Map<String, Object?> get json => {
    'mode': mode ?? 'any',
    'theme': theme,
    'context': context.label,
    'pair': name,
    'kind': kind.name,
    'foreground': hex(foreground),
    'background': hex(background),
    'ratio': double.parse(ratio.toStringAsFixed(2)),
    'min': min ?? 0,
    'enforced': enforced,
    'ok': ok,
  };

  String get row =>
      '${mode ?? '—'}/$theme/${context.label}: $name '
      '${ratio.toStringAsFixed(2)}:1 (min ${min ?? '—'})';
}

class ContrastReport {
  const ContrastReport({required this.pairs, required this.generatedAt});

  final List<ContrastPair> pairs;
  final DateTime generatedAt;

  factory ContrastReport.build() {
    const modes = LiquidGlassMode.values;
    final pairs = <ContrastPair>[];

    for (final mode in modes) {
      final style = GlassTokens.styleOf(mode);
      for (final brightness in Brightness.values) {
        final theme = brightness.name;
        final s = ColorScheme.fromSeed(
          seedColor: LiquidGlassTheme.seedColor,
          brightness: brightness,
        );
        final page = backdropBase(brightness);
        final scrimPage = composite(AppTokens.scrim(brightness), page);
        final card = s.surfaceContainerLow;
        final isGlass = style.shader || style.blurSigma > 0;

        // Panels: text sits directly on the fill.
        for (final context in [SurfaceContext.page, SurfaceContext.scrim]) {
          final backdrop = context == SurfaceContext.page ? page : scrimPage;
          final panel = isGlass
              ? composite(
                  GlassTokens.fill(s, brightness, style, panel: true),
                  backdrop,
                )
              : GlassTokens.offFill(s, brightness);
          final underScrim = context == SurfaceContext.scrim;

          pairs.add(
            ContrastPair(
              mode: mode.name,
              theme: theme,
              context: context,
              name: 'Основной текст на панели',
              kind: PairKind.text,
              foreground: s.onSurface,
              background: panel,
              enforced: underScrim,
            ),
          );
          pairs.add(
            ContrastPair(
              mode: mode.name,
              theme: theme,
              context: context,
              name: 'Вторичный текст на панели',
              kind: PairKind.text,
              foreground: s.onSurfaceVariant,
              background: panel,
              enforced: underScrim,
            ),
          );
          if (isGlass) {
            final rim = GlassTokens.rim(brightness, style);
            pairs.add(
              ContrastPair(
                mode: mode.name,
                theme: theme,
                context: context,
                name: 'Кромка панели',
                kind: PairKind.border,
                foreground: composite(rim, panel),
                background: panel,
                enforced: underScrim,
              ),
            );
            pairs.add(
              ContrastPair(
                mode: mode.name,
                theme: theme,
                context: context,
                name: 'Внутренний блик кромки',
                kind: PairKind.highlight,
                foreground: composite(
                  GlassTokens.rimInner(brightness, style),
                  panel,
                ),
                background: panel,
              ),
            );
          } else {
            pairs.add(
              ContrastPair(
                mode: mode.name,
                theme: theme,
                context: context,
                name: 'Обводка панели',
                kind: PairKind.border,
                foreground: GlassTokens.offOutline(s),
                background: panel,
                enforced: underScrim,
              ),
            );
          }
        }

        // Small controls in the blurred modes: a lighter fill on a card.
        if (style.blurSigma > 0) {
          final control = composite(
            GlassTokens.fill(s, brightness, style),
            card,
          );
          pairs.add(
            ContrastPair(
              mode: mode.name,
              theme: theme,
              context: SurfaceContext.card,
              name: 'Подпись элемента управления',
              kind: PairKind.text,
              foreground: s.onSurfaceVariant,
              background: control,
            ),
          );
        }

        // Mode-independent pairs, once per theme.
        if (mode == modes.first) {
          pairs.add(
            ContrastPair(
              theme: theme,
              context: SurfaceContext.page,
              name: 'Выбранная пилюля сайдбара: подпись на заливке',
              kind: PairKind.text,
              foreground: s.onPrimary,
              background: s.primary,
              enforced: true,
            ),
          );
          pairs.add(
            ContrastPair(
              theme: theme,
              context: SurfaceContext.scrim,
              name: 'Выбранная пилюля сайдбара под затемнением',
              kind: PairKind.text,
              foreground: s.onPrimary,
              background: composite(AppTokens.scrim(brightness), s.primary),
              // Dimmed on purpose under a modal: 3:1 keeps it readable.
              minOverride: PairKind.border.threshold,
              enforced: true,
            ),
          );
          for (final entry in {
            'Текст опасности': AppTokens.danger(brightness),
            'Предупреждение': AppTokens.warning(brightness),
            'Успех': AppTokens.success(brightness),
          }.entries) {
            pairs.add(
              ContrastPair(
                theme: theme,
                context: SurfaceContext.page,
                name: entry.key,
                kind: PairKind.text,
                foreground: entry.value,
                background: page,
              ),
            );
          }
        }
      }
    }

    return ContrastReport(pairs: pairs, generatedAt: DateTime.now());
  }

  String get markdown {
    final buffer = StringBuffer()
      ..writeln('# Контраст пар (WCAG 2.x)')
      ..writeln()
      ..writeln(
        'Текст ≥ 4.5:1, границы ≥ 3:1. Цвета — из `GlassTokens`/`AppTokens`; '
        'полупрозрачные заливки композиционируются над фоном так же, как их '
        'компонует рендерер. Рефракция шейдера и градиент блика не '
        'моделируются — их проверяют скриншоты.',
      )
      ..writeln()
      ..writeln('| Режим | Тема | Контекст | Пара | Тип | Контраст | Порог |')
      ..writeln('|---|---|---|---|---|---:|---:|');
    for (final pair in pairs) {
      buffer.writeln(
        '| ${modeLabel(pair.mode)} | ${themeLabel(pair.theme)} | '
        '${pair.context.label} | ${pair.name} | ${pair.kind.label} | '
        '${pair.ratio.toStringAsFixed(2)}:1 ${status(pair)} | '
        '${pair.min?.toString() ?? '—'} |',
      );
    }
    final failed = pairs.where((pair) => pair.enforced && !pair.ok).length;
    final review = pairs
        .where((pair) => !pair.enforced && pair.min != null && !pair.ok)
        .length;
    buffer
      ..writeln()
      ..writeln(
        'Пар с порогом: ${pairs.where((pair) => pair.min != null).length}; '
        'обязательных ниже порога: **$failed**; '
        'справочных ниже порога: $review.',
      );
    return buffer.toString();
  }

  Object get json => {
    'generatedAt': generatedAt.toIso8601String(),
    'thresholds': {
      'text': PairKind.text.threshold,
      'border': PairKind.border.threshold,
    },
    'pairs': pairs.map((pair) => pair.json).toList(),
  };

  static String status(ContrastPair pair) {
    if (pair.min == null) return 'ℹ️';
    if (pair.ok) return '✅';
    return pair.enforced ? '❌' : '⚠️';
  }

  static String modeLabel(String? mode) => switch (mode) {
    null => '—',
    'full' => 'Полное',
    'simplified' => 'Упрощённое',
    'frosted' => 'Матовое',
    'off' => 'Выключено',
    _ => mode,
  };

  static String themeLabel(String theme) =>
      theme == 'dark' ? 'тёмная' : 'светлая';
}

/// Page colour the blurred backdrop averages to.
Color backdropBase(Brightness brightness) => brightness == Brightness.dark
    ? LiquidGlassTheme.darkBackdropBase.first
    : LiquidGlassTheme.lightBackdropBase.first;

/// Opaque equivalent of a translucent [fill] over [backdrop].
Color composite(Color fill, Color backdrop) => Color.fromARGB(
  255,
  (fill.r * 255 * fill.a + backdrop.r * 255 * (1 - fill.a)).round(),
  (fill.g * 255 * fill.a + backdrop.g * 255 * (1 - fill.a)).round(),
  (fill.b * 255 * fill.a + backdrop.b * 255 * (1 - fill.a)).round(),
);

/// WCAG 2.x contrast ratio of two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

String hex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}'
        .toUpperCase();
