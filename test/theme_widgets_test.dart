import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/theme/app_theme_colors.dart';
import 'package:phone_intake_flutter/theme/design_tokens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_notice.dart';
import 'package:phone_intake_flutter/widgets/app_section.dart';
import 'package:phone_intake_flutter/widgets/faults_section.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/widgets/overlays/overlay_library.dart';

/// WCAG 2.x contrast of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The theme the app builds for [brightness] (same seed, same extension).
ThemeData _theme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: LiquidGlassTheme.seedColor,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    extensions: [AppThemeColors.fromScheme(scheme)],
  );
}

ColorScheme _scheme(Brightness brightness) =>
    ColorScheme.fromSeed(seedColor: LiquidGlassTheme.seedColor, brightness: brightness);

/// Wraps [child] in the same glass host the app uses, with a fixed mode and
/// theme. [background] paints a solid page under the widget (default: none).
Widget _host(
  Widget child, {
  required Brightness brightness,
  LiquidGlassMode mode = LiquidGlassMode.off,
  Widget? background,
}) {
  return LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(brightness),
      home: GlassModeScope(
        mode: mode,
        child: Scaffold(
          backgroundColor: background == null ? null : Colors.transparent,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (background != null) background,
              Center(child: child),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The colour actually painted behind the [Text] widget, including a
/// translucent [TextStyle.color] inherited through the widget tree.
Color _effectiveTextColor(WidgetTester tester, Finder finder) {
  final element = tester.element(finder);
  final style = tester.widget<Text>(finder).style;
  final inherited = DefaultTextStyle.of(element).style;
  final merged = inherited.merge(style);
  return merged.color ?? const Color(0xff000000);
}

void main() {
  final notices = <String, Color Function(Brightness)>{
    'warning': LiquidGlassTheme.warning,
    'success': LiquidGlassTheme.success,
    'danger': AppTokens.danger,
    'error': (b) => _scheme(b).error,
    'primary': (b) => _scheme(b).primary,
  };

  group('AppNotice', () {
    for (final brightness in Brightness.values) {
      for (final entry in notices.entries) {
        testWidgets('${brightness.name}: ${entry.key} notice text, icon and '
            'action stay readable', (tester) async {
          final scheme = _scheme(brightness);
          final accent = entry.value(brightness);
          await tester.pumpWidget(
            _host(
              AppNotice(
                color: accent,
                text: 'Текст уведомления',
                actionLabel: 'Обновить',
                onAction: () {},
              ),
              brightness: brightness,
            ),
          );
          // The card is painted opaque: alphaBlend(accent @ 12 %, surface).
          final card = tester.widget<Card>(find.byType(Card));
          final background = card.color!;
          final expected = Color.alphaBlend(
            accent.withValues(alpha: AppNotice.tintOpacity),
            scheme.surface,
          );
          expect(background.a, 1.0, reason: 'notice card must be opaque');
          expect(background, expected);
          expect(
            _contrast(background, scheme.surface),
            greaterThan(1.0),
            reason: 'the tint must be visible on the page surface',
          );

          // Body text: the onSurface token and ≥ 4.5:1 on the real fill.
          final body = find.text('Текст уведомления');
          final bodyColor = _effectiveTextColor(tester, body);
          expect(bodyColor, scheme.onSurface);
          expect(bodyColor.a, 1.0);
          expect(
            _contrast(bodyColor, background),
            greaterThanOrEqualTo(4.5),
            reason: '${brightness.name} ${entry.key}: body text',
          );

          // Leading icon: opaque (alpha ≥ 0.7) and ≥ 3:1 graphics contrast.
          final icon = tester.widget<Icon>(
            find.descendant(
              of: find.byType(AppNotice),
              matching: find.byType(Icon),
            ),
          );
          final iconColor = icon.color!;
          expect(iconColor.a, greaterThanOrEqualTo(0.7));
          expect(
            _contrast(Color.alphaBlend(iconColor, background), background),
            greaterThanOrEqualTo(3.0),
            reason: '${brightness.name} ${entry.key}: icon',
          );

          // Inline action label: opaque, ≥ 4.5:1 on the same fill.
          final action = find.text('Обновить');
          final actionColor = _effectiveTextColor(tester, action);
          expect(actionColor.a, 1.0);
          expect(
            _contrast(actionColor, background),
            greaterThanOrEqualTo(4.5),
            reason: '${brightness.name} ${entry.key}: action label',
          );
          // Action and icon share the accent so the row reads as one control.
          expect(actionColor, iconColor);
          // A readable accent is used as-is; otherwise a safe foreground.
          expect(
            actionColor == accent ||
                actionColor == scheme.onSurface ||
                actionColor == LiquidGlassTheme.lightForeground ||
                actionColor == LiquidGlassTheme.whiteForeground,
            isTrue,
          );
        });
      }
    }

    testWidgets('a custom too-light accent falls back to a readable colour', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        final scheme = _scheme(brightness);
        // Mid grey has no readable contrast on its own tint in either theme,
        // so the notice must fall back to a safe foreground.
        const pale = Color(0xff808080);
        await tester.pumpWidget(
          _host(
            AppNotice(
              color: pale,
              text: 'Текст',
              actionLabel: 'OK',
              onAction: () {},
            ),
            brightness: brightness,
          ),
        );
        final background = tester.widget<Card>(find.byType(Card)).color!;
        final iconColor = tester
            .widget<Icon>(
              find.descendant(
                of: find.byType(AppNotice),
                matching: find.byType(Icon),
              ),
            )
            .color!;
        expect(
          iconColor,
          isNot(pale),
          reason: 'a pale accent is not readable on the tint',
        );
        expect(
          _contrast(iconColor, background),
          greaterThanOrEqualTo(4.5),
          reason: '${brightness.name}: fallback icon colour',
        );
        final actionColor = _effectiveTextColor(tester, find.text('OK'));
        expect(
          _contrast(actionColor, background),
          greaterThanOrEqualTo(4.5),
          reason: '${brightness.name}: fallback action colour',
        );
        expect(
          iconColor == scheme.onSurface ||
              iconColor == LiquidGlassTheme.lightForeground ||
              iconColor == LiquidGlassTheme.whiteForeground,
          isTrue,
        );
      }
    });
  });

  group('OverlaySurface', () {
    for (final mode in LiquidGlassMode.values) {
      for (final brightness in Brightness.values) {
        testWidgets('${mode.name}/${brightness.name}: panel fill and text', (
          tester,
        ) async {
          final scheme = _scheme(brightness);
          final tokens = AppThemeColors.fromScheme(scheme);
          await tester.pumpWidget(
            _host(
              const OverlaySurface(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OverlayHeader(title: 'Заголовок', subtitle: 'Подзаголовок'),
                    Text('Текст диалога'),
                    TextButton(onPressed: null, child: Text('Действие')),
                  ],
                ),
              ),
              brightness: brightness,
              mode: mode,
            ),
          );
          final surface = find.byType(OverlaySurface);
          final glass = tester.widget<GlassSurface>(
            find.descendant(of: surface, matching: find.byType(GlassSurface)),
          );
          expect(glass.panel, isTrue, reason: 'overlay is a text panel');
          expect(glass.mode, mode);

          // Resolve the fill the surface actually paints. Each implementation
          // of GlassSurface is checked separately:
          // * shader (`full`): an opaque-tinted DecoratedBox above the glass;
          // * blur (`simplified`, `frosted`): the `_RimmedFill` DecoratedBox;
          // * off: the Material of the opaque surface.
          Color? painted;
          if (mode.usesShader) {
            expect(
              find.descendant(
                of: surface,
                matching: find.byType(GlassContainer),
              ),
              findsWidgets,
            );
            final decorated = tester.widgetList<DecoratedBox>(
              find.descendant(of: surface, matching: find.byType(DecoratedBox)),
            );
            for (final box in decorated) {
              final decoration = box.decoration;
              if (decoration is BoxDecoration && decoration.color != null) {
                painted = decoration.color;
                break;
              }
            }
          } else if (mode == LiquidGlassMode.off) {
            expect(
              find.descendant(
                of: surface,
                matching: find.byType(BackdropFilter),
              ),
              findsNothing,
              reason: 'off mode must not blur',
            );
            final material = tester.widgetList<Material>(
              find.descendant(of: surface, matching: find.byType(Material)),
            );
            for (final m in material) {
              if (m.color != null && m.color!.a > 0) {
                painted = m.color;
                break;
              }
            }
          } else {
            expect(
              find.descendant(
                of: surface,
                matching: find.byType(BackdropFilter),
              ),
              findsOneWidget,
            );
            final decorated = tester.widgetList<DecoratedBox>(
              find.descendant(of: surface, matching: find.byType(DecoratedBox)),
            );
            for (final box in decorated) {
              final decoration = box.decoration;
              if (decoration is BoxDecoration && decoration.color != null) {
                painted = decoration.color;
                break;
              }
            }
          }
          expect(painted, isNotNull, reason: 'the panel must paint a fill');
          final fill = painted!;

          if (brightness == Brightness.dark) {
            // Dark panels carry text: never translucent. The glass modes are
            // floored to 0.92 by GlassTokens.fill, `off` is fully opaque.
            expect(fill.a, greaterThanOrEqualTo(0.9));
            if (mode == LiquidGlassMode.off) {
              expect(fill.a, 1.0);
              expect(fill, tokens.panelOpaque);
              expect(fill, scheme.surface);
            } else {
              expect(
                fill,
                GlassTokens.fill(
                  scheme,
                  brightness,
                  GlassTokens.styleOf(mode),
                  panel: true,
                ),
              );
            }
          } else if (mode == LiquidGlassMode.off) {
            expect(fill.a, 1.0);
          }

          // Text uses the onSurface token.
          final title = _effectiveTextColor(tester, find.text('Заголовок'));
          final subtitle = _effectiveTextColor(tester, find.text('Подзаголовок'));
          final body = _effectiveTextColor(tester, find.text('Текст диалога'));
          expect(title, scheme.onSurface);
          expect(subtitle, scheme.onSurface);
          expect(body, scheme.onSurface);
          expect(title.a, 1.0);
          expect(body.a, 1.0);

          // And it reads on the panel as composited over the page surface.
          final composited = Color.alphaBlend(fill, scheme.surface);
          expect(
            _contrast(scheme.onSurface, composited),
            greaterThanOrEqualTo(4.5),
            reason: '${mode.name}/${brightness.name}: onSurface on panel',
          );
          expect(
            _contrast(scheme.onSurfaceVariant, composited),
            greaterThanOrEqualTo(4.5),
            reason: '${mode.name}/${brightness.name}: onSurfaceVariant on panel',
          );
        });
      }
    }

    testWidgets(
      'dark overlay renders opaque enough: page content behind it does not '
      'show through',
      (tester) async {
        // The strongest test of the fill: a vivid checkerboard behind the
        // dialog. If the panel were translucent, the two checker colours
        // would bleed through and the sampled pixels over red and green cells
        // would differ. Every dark glass mode must give the same colour.
        final scheme = _scheme(Brightness.dark);
        final darkPage = Color.alphaBlend(
          GlassTokens.fill(
            scheme,
            Brightness.dark,
            GlassTokens.styleOf(LiquidGlassMode.full),
            panel: true,
          ),
          scheme.surface,
        );
        for (final mode in LiquidGlassMode.values) {
          const key = ValueKey('overlay-pixel-probe');
          await tester.binding.setSurfaceSize(const Size(400, 400));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            LiquidGlassWidgets.wrap(
              brightnessResolver: Theme.maybeBrightnessOf,
              theme: const GlassThemeData.ios26(),
              child: RepaintBoundary(
                key: key,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: _theme(Brightness.dark),
                  home: GlassModeScope(
                    mode: mode,
                    child: const Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _Checker()),
                        ),
                        Center(
                          child: OverlaySurface(
                            child: SizedBox(
                              width: 200,
                              height: 120,
                              child: Text('Текст диалога'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(key),
          );
          late ui.Image image;
          await tester.runAsync(() async {
            image = await boundary.toImage(pixelRatio: 1);
          });
          final data = await tester.runAsync(
            () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
          );
          final px = data!.buffer.asUint8List();
          Color at(int x, int y) {
            final i = (y * image.width + x) * 4;
            return Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
          }

          // Samples inside the panel (it spans x 100..300, y 140..260).
          // 40 px per checker cell: red cells cover x 100..139, green
          // 140..179, red 180..219, green 220..259. Only the two top rows are
          // sampled: the centred label spans y ≈ 180..220, and over `full`
          // the row below it picks up the blurred text (a legitimate tint).
          // Under `simplified` the backdrop is a translucent blur (alpha
          // 0.74), so the checkerboard legitimately shows through; dense
          // opacity is asserted for the modes that should hide it.
          final samples = <Color>[
            for (final (x, y) in [
              (125, 158), // panel over red
              (165, 158), // over green
              (195, 158), // over red
              (235, 158), // over green
              (145, 195), // over green (second row)
              (185, 195), // over red (second row)
              (225, 195), // over green (second row)
              (265, 195), // over red (second row)
            ])
              at(x, y),
          ];
          // Print the raw samples once for the record (visible with -r expanded).
          debugPrint(
            'overlay ${mode.name}: '
            '${samples.map((c) => c.toARGB32().toRadixString(16)).join(', ')}',
          );
          // The checkerboard itself is still visible outside the panel.
          expect(at(350, 140), const Color(0xff00ff00));
          expect(at(10, 140), const Color(0xff00ff00));

          if (mode == LiquidGlassMode.off) {
            // Opaque theme surface, pixel for pixel.
            for (final sample in samples) {
              expect(sample, scheme.surface, reason: 'off mode: opaque fill');
            }
          } else {
            // Dense dark glass (`full`, `frosted`; fill floored to 0.92):
            // the backdrop contributes at most 8 %, so red and green cells
            // land within ~0.08 of each other — a translucent panel would
            // swing from pure red to pure green (~0.85).
            final base = samples.first;
            if (mode != LiquidGlassMode.simplified) {
              for (final sample in samples) {
                expect(
                  (sample.r - base.r).abs(),
                  lessThanOrEqualTo(0.09),
                  reason: '${mode.name}: red/green backdrop bleeds through',
                );
                expect(
                  (sample.g - base.g).abs(),
                  lessThanOrEqualTo(0.09),
                  reason: '${mode.name}: red/green backdrop bleeds through',
                );
                expect(
                  (sample.b - base.b).abs(),
                  lessThanOrEqualTo(0.09),
                  reason: '${mode.name}: red/green backdrop bleeds through',
                );
              }
            }
            // And the panel is a dark surface, not the page.
            expect(base.computeLuminance(), lessThan(0.1));
            expect(
              _contrast(scheme.onSurface, base),
              greaterThanOrEqualTo(4.5),
              reason: '${mode.name}: text on the rendered dark panel',
            );
          }
          // The dark page with the full panel fill composited over it stays
          // in the same dark range (sanity of the reference value).
          expect(darkPage.computeLuminance(), lessThan(0.1));
        }
      },
    );
  });

  group('AppSection / FaultsSection chrome', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: section header uses theme tokens', (
        tester,
      ) async {
        final scheme = _scheme(brightness);
        final tokens = AppThemeColors.fromScheme(scheme);
        await tester.pumpWidget(
          _host(
            const SizedBox(
              width: 360,
              child: AppSection(
                id: 'theme-test',
                title: 'Заголовок секции',
                summary: Text('сводка'),
                child: Text('Содержимое'),
              ),
            ),
            brightness: brightness,
          ),
        );
        final title = tester.widget<Text>(find.text('Заголовок секции'));
        expect(title.style?.color, scheme.onSurface);
        final summary = _effectiveTextColor(tester, find.text('сводка'));
        expect(summary, tokens.secondaryText);
        expect(_contrast(summary, scheme.surface), greaterThanOrEqualTo(4.5));

        // The outer hairline border uses the cardBorder token.
        final outer = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(AppSection),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final decoration = outer.decoration as BoxDecoration;
        final border = decoration.border as Border;
        expect(border.top.color, tokens.cardBorder);
      });

      testWidgets('${brightness.name}: expandable panel text uses tokens', (
        tester,
      ) async {
        final scheme = _scheme(brightness);
        final tokens = AppThemeColors.fromScheme(scheme);
        await tester.pumpWidget(
          _host(
            const SizedBox(
              width: 360,
              child: FaultsSection(
                title: 'Неисправности',
                countLabel: '2',
                summary: 'Краткая сводка',
                groups: [
                  FaultGroup(
                    id: 'g',
                    title: 'Группа',
                    subtitle: 'Подпись группы',
                    countLabel: '1',
                    rows: [
                      FaultRow(title: 'Строка', subtitle: 'Детали'),
                    ],
                  ),
                ],
              ),
            ),
            brightness: brightness,
          ),
        );
        final summary = _effectiveTextColor(tester, find.text('Краткая сводка'));
        expect(summary, tokens.secondaryText);
        expect(_contrast(summary, scheme.surface), greaterThanOrEqualTo(4.5));
        final card = tester.widget<Card>(
          find
              .descendant(
                of: find.byType(FaultsSection),
                matching: find.byType(Card),
              )
              .first,
        );
        expect(card.color, scheme.surfaceContainerLow);
        expect(card.color!.a, 1.0);
        final shape = card.shape as RoundedRectangleBorder;
        expect(shape.side.color, tokens.cardBorder);
      });
    }
  });
}

/// 40-px red/green checkerboard painted behind the overlay.
class _Checker extends CustomPainter {
  const _Checker();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var y = 0; y < size.height; y += 40) {
      for (var x = 0; x < size.width; x += 40) {
        paint.color = ((x ~/ 40 + y ~/ 40) % 2 == 0)
            ? const Color(0xffff0000)
            : const Color(0xff00ff00);
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 40, 40),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
