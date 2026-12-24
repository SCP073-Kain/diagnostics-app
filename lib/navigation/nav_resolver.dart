import 'package:flutter/widgets.dart';

import '../theme/app_dimens.dart';

/// Единый резолвер режима навигации (задача N-03, решение R2).
///
/// Один источник истины для вопроса «какая навигация на этом кадре»:
/// раньше решение принималось инлайн-условиями в `app.dart` (LayoutBuilder
/// с `shellPhoneBreakpoint` / `shellDesktopBreakpoint`), теперь каждый
/// вызов проходит через [NavResolver.resolve], и тесты проверяют правило
/// напрямую.
///
/// Правило (согласовано с лидом 2026-12-24):
/// * `width >= shellDesktopBreakpoint` (1000) — постоянный desktop-сайдбар;
///   гамбургера нет, expanded/collapsed определяется шириной автоматически;
/// * портретная ориентация (`height >= width`) и `width < shellPhoneBreakpoint`
///   (600) — нижний бар с 4 пунктами (Приёмка / Журнал / Статистика /
///   О тестере) + гамбургер в шапке + drawer; раздел «Устройство» доступен
///   ТОЛЬКО через drawer (требование R2), поэтому ни один пункт бара не
///   выделен, пока активен «Устройство»;
/// * всё остальное (ландшафт телефона, узкое настольное окно) — компактный
///   прокручиваемый icon-rail с Tooltip вместо подписей; гамбургера нет.
enum NavMode { desktopSidebar, landscapeRail, bottomBar }

/// Результат разрешения навигации для одного кадра.
class NavDecision {
  const NavDecision({
    required this.mode,
    required this.showHamburger,
    required this.showDrawer,
    required this.sidebarExpanded,
  });

  final NavMode mode;

  /// Гамбургер в шапке показывается только в режиме нижнего бара: в
  /// desktop-сайдбаре сворачивание определяется шириной автоматически,
  /// в rail подписи и так заменены Tooltip.
  final bool showHamburger;

  /// Drawer (панель со всеми пятью разделами) нужен только в режиме нижнего
  /// бара — там он единственный путь к «Устройству».
  final bool showDrawer;

  /// Desktop-сайдбар с подписями (широкие окна). Rail всегда компактный.
  final bool sidebarExpanded;

  @override
  bool operator ==(Object other) =>
      other is NavDecision &&
      other.mode == mode &&
      other.showHamburger == showHamburger &&
      other.showDrawer == showDrawer &&
      other.sidebarExpanded == sidebarExpanded;

  @override
  int get hashCode =>
      Object.hash(mode, showHamburger, showDrawer, sidebarExpanded);

  @override
  String toString() =>
      'NavDecision(${mode.name}, hamburger: $showHamburger, drawer: $showDrawer)';
}

class NavResolver {
  const NavResolver._();

  /// Разделы, которые несёт нижний бар, в порядке бар-локальных индексов
  /// (0..3). Раздел «Устройство» (3) намеренно отсутствует: по R2 он
  /// доступен только через drawer, поэтому его нет и в свайп-порядке.
  static const List<int> bottomBarSections = [0, 1, 2, 4];

  /// Бар-локальный индекс раздела или null, если у раздела нет пункта бара
  /// («Устройство»): активный бар без выделенного пункта.
  static int? bottomBarIndexOf(int section) {
    final index = bottomBarSections.indexOf(section);
    return index < 0 ? null : index;
  }

  /// Отступ от левого края, внутри которого горизонтальный drag по бару
  /// не стартует: там живёт системный жест «назад», и перетягивание
  /// индикатора в этой зоне конфликтует с ним (iPhone-стиль).
  static const double backGestureMargin = 24;

  /// Может ли drag по бару начаться в этой глобальной X-координате.
  /// [systemGestureInsets] — из `MediaQuery.systemGestureInsetsOf`.
  static bool allowsDragStart(
    double globalDx,
    EdgeInsets systemGestureInsets,
  ) => globalDx > systemGestureInsets.left + backGestureMargin;

  /// Основная точка входа. Все входные данные перечислены явно, чтобы
  /// резолвер было возможно тестировать без полноценного дерева виджетов;
  /// [textScaler], [systemGestureInsets] и [reduceMotion] входят в контракт
  /// (жестовая логика и измерение портов читают их там же), само правило
  /// режима зависит только от ширины, высоты и ориентации.
  static NavDecision resolve({
    required double width,
    required double height,
    required TextScaler textScaler,
    EdgeInsets systemGestureInsets = EdgeInsets.zero,
    bool reduceMotion = false,
  }) {
    final portrait = height >= width;
    if (width >= AppDimens.shellDesktopBreakpoint) {
      return const NavDecision(
        mode: NavMode.desktopSidebar,
        showHamburger: false,
        showDrawer: false,
        sidebarExpanded: true,
      );
    }
    if (portrait && width < AppDimens.shellPhoneBreakpoint) {
      return const NavDecision(
        mode: NavMode.bottomBar,
        showHamburger: true,
        showDrawer: true,
        sidebarExpanded: false,
      );
    }
    return const NavDecision(
      mode: NavMode.landscapeRail,
      showHamburger: false,
      showDrawer: false,
      sidebarExpanded: false,
    );
  }

  /// Измерение пунктов по реальным размерам (паттерн TextPainter из
  /// `AppAnswerChoices`, app_controls.dart): решение «влезают ли подписи»
  /// принимается по фактической ширине текста при текущем textScaler, а не
  /// по магической константе ширины.
  ///
  /// Возвращает true, если каждая подпись помещается в [maxWidth] не более
  /// чем в [maxLines] строк — rail тогда может показывать подписи; иначе
  /// rail остаётся иконками с Tooltip.
  static bool labelsFit({
    required List<String> labels,
    required double maxWidth,
    required TextScaler textScaler,
    required TextStyle style,
    int maxLines = 1,
  }) {
    if (maxWidth <= 0) return false;
    for (final label in labels) {
      // The ellipsis is required for [TextPainter.didExceedMaxLines] to
      // ever report true: without it the overflowing line is silently
      // clipped to the constraint and the width check alone reports a fit
      // for any text scale.
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);
      final fits = !painter.didExceedMaxLines && painter.width <= maxWidth;
      painter.dispose();
      if (!fits) return false;
    }
    return true;
  }
}
