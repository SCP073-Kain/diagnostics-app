import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/navigation/nav_resolver.dart';
import 'package:phone_intake_flutter/theme/app_dimens.dart';

void main() {
  group('NavResolver.resolve', () {
    const scaler = TextScaler.noScaling;

    test('desktop width (>= 1000): permanent sidebar, no hamburger', () {
      final decision = NavResolver.resolve(
        width: 1280,
        height: 900,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.desktopSidebar);
      expect(decision.sidebarExpanded, isTrue);
      expect(
        decision.showHamburger,
        isFalse,
        reason: 'desktop sidebar folds by width, not by a hamburger',
      );
      expect(decision.showDrawer, isFalse);
    });

    test('exactly the desktop breakpoint is sidebar', () {
      final decision = NavResolver.resolve(
        width: AppDimens.shellDesktopBreakpoint,
        height: 800,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.desktopSidebar);
    });

    test('phone landscape: compact rail, no hamburger, no drawer', () {
      final decision = NavResolver.resolve(
        width: 740,
        height: 360,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.landscapeRail);
      expect(decision.showHamburger, isFalse);
      expect(decision.showDrawer, isFalse);
    });

    test('phone portrait (< 600): bottom bar + hamburger + drawer', () {
      final decision = NavResolver.resolve(
        width: 360,
        height: 740,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.bottomBar);
      expect(
        decision.showHamburger,
        isTrue,
        reason: 'the hamburger lives in the header only in this mode',
      );
      expect(decision.showDrawer, isTrue);
      expect(decision.sidebarExpanded, isFalse);
    });

    test('landscape-shaped narrow window is a rail, not a bottom bar', () {
      final decision = NavResolver.resolve(
        width: 500,
        height: 360,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.landscapeRail);
    });

    test('exactly 600 in portrait is not the bottom bar', () {
      final decision = NavResolver.resolve(
        width: AppDimens.shellPhoneBreakpoint,
        height: 900,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.landscapeRail);
    });

    test('square-ish narrow desktop window resolves by the same rule', () {
      // Portrait shape under 600 dp: the rule is orientation + width, the
      // platform is not part of the contract.
      final decision = NavResolver.resolve(
        width: 480,
        height: 720,
        textScaler: scaler,
      );
      expect(decision.mode, NavMode.bottomBar);
    });
  });

  group('bottom bar sections (R2)', () {
    test('the bar carries exactly four sections', () {
      expect(NavResolver.bottomBarSections, hasLength(4));
      expect(NavResolver.bottomBarSections, [0, 1, 2, 4]);
    });

    test('«Устройство» has no bar tab', () {
      expect(
        NavResolver.bottomBarIndexOf(3),
        isNull,
        reason: '«Устройство» is reachable only through the drawer',
      );
    });

    test('tabbed sections resolve to contiguous bar-local indices', () {
      expect(NavResolver.bottomBarIndexOf(0), 0);
      expect(NavResolver.bottomBarIndexOf(1), 1);
      expect(NavResolver.bottomBarIndexOf(2), 2);
      expect(NavResolver.bottomBarIndexOf(4), 3);
    });
  });

  group('back-gesture zone', () {
    test('a drag inside the left inset + margin never starts', () {
      const insets = EdgeInsets.only(left: 16);
      expect(
        NavResolver.allowsDragStart(
          insets.left + NavResolver.backGestureMargin - 1,
          insets,
        ),
        isFalse,
      );
    });

    test('a drag beyond the zone starts', () {
      const insets = EdgeInsets.only(left: 16);
      expect(
        NavResolver.allowsDragStart(
          insets.left + NavResolver.backGestureMargin,
          insets,
        ),
        isFalse,
        reason: 'the margin itself is still the reserved zone',
      );
      expect(
        NavResolver.allowsDragStart(
          insets.left + NavResolver.backGestureMargin + 1,
          insets,
        ),
        isTrue,
      );
    });

    test('without insets only the 24 dp margin is reserved', () {
      expect(NavResolver.allowsDragStart(24, EdgeInsets.zero), isFalse);
      expect(NavResolver.allowsDragStart(25, EdgeInsets.zero), isTrue);
    });
  });

  group('NavResolver.labelsFit (rail ports by measurement)', () {
    const style = TextStyle(fontSize: 12);

    test('a short label fits a wide column', () {
      expect(
        NavResolver.labelsFit(
          labels: const ['Меню'],
          maxWidth: 100,
          textScaler: TextScaler.noScaling,
          style: style,
        ),
        isTrue,
      );
    });

    test('a long label does not fit a narrow rail column', () {
      expect(
        NavResolver.labelsFit(
          labels: const ['Статистика'],
          maxWidth: 68,
          textScaler: TextScaler.noScaling,
          style: style,
        ),
        isFalse,
      );
    });

    test('larger text scale can break a fit that held at 1.0x', () {
      // The test environment's font (Ahem) renders every glyph as a square
      // of the font size: 5 glyphs at 12 px = 60 px fit the 90 px column at
      // 1.0x, and 120 px overflow it at 2.0x. Real localized labels ('О
      // тестере') are wider than their glyph count suggests, so the column
      // and the label length are chosen for Ahem, not for production text.
      const labels = ['ААААА'];
      final at1 = NavResolver.labelsFit(
        labels: labels,
        maxWidth: 90,
        textScaler: TextScaler.noScaling,
        style: style,
      );
      final at2 = NavResolver.labelsFit(
        labels: labels,
        maxWidth: 90,
        textScaler: const TextScaler.linear(2.0),
        style: style,
      );
      expect(at1, isTrue, reason: '5 glyphs × 12 px fit 90 px at 1.0x');
      expect(at2, isFalse, reason: '5 glyphs × 24 px overflow 90 px at 2.0x');
    });

    test('non-positive width never fits', () {
      expect(
        NavResolver.labelsFit(
          labels: const ['A'],
          maxWidth: 0,
          textScaler: TextScaler.noScaling,
          style: style,
        ),
        isFalse,
      );
    });
  });
}
