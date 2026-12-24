import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';
import 'package:phone_intake_flutter/theme/glass_tokens.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/app_controls.dart';
import 'package:phone_intake_flutter/widgets/glass_sidebar.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';

/// Structural guarantees of the glass visual polish.
///
/// Defect B: the sidebar looks the same in `full` and `simplified` — the
/// difference must live only in the glass treatment, never in the layout,
/// sizes, pill colors or content. This is asserted by resolving the
/// destination's parameters in every mode and comparing them.
///
/// Defect C: the bottom bar indicator is real glass in every mode and lands
/// exactly on the selected tab once the spring settles.
void main() {
  Widget wrap(Widget child, {bool dark = false}) => LiquidGlassWidgets.wrap(
    brightnessResolver: Theme.maybeBrightnessOf,
    theme: const GlassThemeData.ios26(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: LocaleController.supportedLocales,
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        colorSchemeSeed: LiquidGlassTheme.seedColor,
        useMaterial3: true,
      ),
      home: Scaffold(
        body: Center(child: SizedBox(width: 380, child: child)),
      ),
    ),
  );

  group('sidebar structure is mode-independent (defect B)', () {
    for (final brightness in Brightness.values) {
      for (final selected in [true, false]) {
        testWidgets(
          '${brightness.name} selected=$selected: every mode resolves the '
          'same pill structure',
          (tester) async {
            final resolved = <LiquidGlassMode, AppSurfaceButton>{};
            for (final mode in LiquidGlassMode.values) {
              await tester.pumpWidget(
                wrap(
                  GlassSidebarDestination(
                    icon: Icons.home_outlined,
                    selectedIcon: Icons.home,
                    label: 'Приёмка',
                    selected: selected,
                    mode: mode,
                    quality: LiquidGlassTheme.maxQuality(
                      mode,
                      TargetPlatform.macOS,
                    ),
                    onPressed: () {},
                  ),
                  dark: brightness == Brightness.dark,
                ),
              );
              final button = tester.widget<AppSurfaceButton>(
                find.byType(AppSurfaceButton),
              );
              resolved[mode] = button;
            }

            final scheme = ColorScheme.fromSeed(
              seedColor: LiquidGlassTheme.seedColor,
              brightness: brightness,
            );
            final reference = resolved[LiquidGlassMode.full]!;
            // The resolved structure itself is correct…
            expect(reference.solidColor, selected ? scheme.primary : null);
            expect(
              reference.tintColor,
              selected ? scheme.primary.withValues(alpha: 0.82) : null,
            );
            expect(
              reference.foregroundColor,
              selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            );
            expect(reference.width, AppDimens.sidebarItemWidth);
            expect(reference.height, AppDimens.sidebarItemHeight);
            expect(
              reference.borderRadius,
              BorderRadius.circular(AppDimens.sidebarItemRadius),
            );
            // …and identical in every other mode.
            for (final mode in LiquidGlassMode.values) {
              final other = resolved[mode]!;
              expect(
                other.solidColor,
                reference.solidColor,
                reason: '$mode solidColor',
              );
              expect(
                other.tintColor,
                reference.tintColor,
                reason: '$mode tintColor',
              );
              expect(
                other.foregroundColor,
                reference.foregroundColor,
                reason: '$mode foregroundColor',
              );
              expect(other.width, reference.width, reason: '$mode width');
              expect(other.height, reference.height, reason: '$mode height');
              expect(
                other.borderRadius,
                reference.borderRadius,
                reason: '$mode borderRadius',
              );
              expect(other.padding, reference.padding, reason: '$mode padding');
            }
          },
        );
      }
    }
  });

  group('bottom bar indicator (defect C)', () {
    for (final mode in LiquidGlassMode.values) {
      final quality = LiquidGlassTheme.maxQuality(mode, TargetPlatform.macOS);

      testWidgets(
        '${mode.name}: indicator settles exactly on the selected tab',
        (tester) async {
          const selectedIndex = 2;
          await tester.binding.setSurfaceSize(const Size(420, 160));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            wrap(
              AppBottomNavigationBar(
                selectedIndex: 0,
                onSelected: (_) {},
                mode: mode,
                quality: quality,
              ),
            ),
          );
          // Move through the real gesture path so the spring runs and its
          // completion pin is exercised.
          await tester.tap(find.byType(InkWell).at(selectedIndex));
          // The shader glass keeps animating, so pumpAndSettle never returns;
          // a fixed frame budget lets the spring finish and the pin apply.
          for (var frame = 0; frame < 40; frame++) {
            await tester.pump(const Duration(milliseconds: 50));
          }

          final barWidth = tester
              .getSize(find.byType(AppBottomNavigationBar))
              .width;
          final innerWidth = barWidth - GlassTokens.barHorizontalPadding * 2;
          final tabCount = find
              .descendant(
                of: find.byType(AppBottomNavigationBar),
                matching: find.byType(InkWell),
              )
              .evaluate()
              .length;
          expect(tabCount, 4, reason: 'R2: the bar carries four sections');
          final slotWidth = innerWidth / tabCount;

          // The indicator is the only glass surface whose child is the empty
          // expand box; its nearest Positioned ancestor is the indicator slot.
          final indicator = tester
              .widgetList<GlassSurface>(
                find.descendant(
                  of: find.byType(AppBottomNavigationBar),
                  matching: find.byType(GlassSurface),
                ),
              )
              .singleWhere((s) => s.child is SizedBox);
          final positioned = tester.widget<Positioned>(
            find
                .ancestor(
                  of: find.byWidget(indicator),
                  matching: find.byType(Positioned),
                )
                .first,
          );
          expect(
            positioned.left,
            closeTo(
              selectedIndex * slotWidth + GlassTokens.barIndicatorInset,
              0.01,
            ),
          );
          expect(
            positioned.width,
            closeTo(slotWidth - GlassTokens.barIndicatorInset * 2, 0.01),
          );
          expect(
            positioned.height,
            closeTo(
              GlassTokens.barHeight - GlassTokens.barIndicatorInset * 2,
              0.01,
            ),
          );
        },
      );

      testWidgets(
        '${mode.name}: bar is a panel and the indicator is a glass surface',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(420, 160));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            wrap(
              AppBottomNavigationBar(
                selectedIndex: 0,
                onSelected: (_) {},
                mode: mode,
                quality: quality,
              ),
            ),
          );
          for (var frame = 0; frame < 10; frame++) {
            await tester.pump(const Duration(milliseconds: 50));
          }

          final surfaces = tester
              .widgetList<GlassSurface>(
                find.descendant(
                  of: find.byType(AppBottomNavigationBar),
                  matching: find.byType(GlassSurface),
                ),
              )
              .toList();
          // The bar panel plus the indicator.
          expect(surfaces.length, 2);
          final panel = surfaces.firstWhere((s) => s.panel);
          final indicator = surfaces.firstWhere((s) => !s.panel);
          expect(panel.mode, mode);
          expect(indicator.mode, mode);
          expect(indicator.child, isA<SizedBox>());

          // In `full` the indicator goes through the package shader glass;
          // every other mode resolves through the shared non-shader path.
          final shaderGlass = find.descendant(
            of: find.byWidget(indicator),
            matching: find.byType(GlassContainer),
          );
          if (mode.usesShader) {
            expect(shaderGlass, findsWidgets);
          } else {
            expect(shaderGlass, findsNothing);
          }
        },
      );
    }
  });
}
