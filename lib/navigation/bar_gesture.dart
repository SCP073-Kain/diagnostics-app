import 'package:flutter/widgets.dart';

/// Состояние горизонтального iPhone-стиля свайпа по нижнему бару (задача
/// N-03). Владелец drag — GestureDetector на самой панели; этот класс —
/// чистая машина состояний между жестом и анимацией панели, чтобы жестовая
/// логика жила отдельно от визуала (`AppCollapsingBottomBar` /
/// `AppBottomNavigationBar` только подписываются на её колбэки).
///
/// Контракт:
/// * [start] — палец коснулся панели; позиция индикатора перестаёт
///   следовать за пружиной и начинает следовать за пальцем;
/// * [update] — индикатор двигается против направления пальца
///   («свайп влево = следующий пункт», pager-направление), ближайший
///   пункт отслеживается, смена ближайшего — [onNearestChanged]
///   (точка хаптики);
/// * [end] — пружинное примагничивание: короткий быстрый flick двигает
///   ровно на один пункт (по скорости отпускания), медленный drag
///   прилипает к ближайшему; целевой пункт и скорость отпускаются
///   в [onSettle], панель сама играет пружину;
/// * [cancel] — жест прерван системой: панель возвращается к пункту,
///   который был ближайшим на момент прерывания.
///
/// [dragging] — драйвер «линзы»: панель слегка увеличивает активный пункт
/// во время drag и возвращает масштаб 1.0 на отпускании (Reduce Motion
/// отключает увеличение — решение за панелью).
class BarDragController {
  BarDragController({
    required this.upperBound,
    required this.onPosition,
    required this.onNearestChanged,
    required this.onSettle,
  });

  /// Верхняя граница бар-локальной позиции (tabCount − 1).
  final double upperBound;

  /// Дробная бар-локальная позиция индикатора во время drag.
  final ValueChanged<double> onPosition;

  /// Смена ближайшего пункта во время drag (бар играет хаптику).
  final ValueChanged<int> onNearestChanged;

  /// Пружинное примагничивание: `(целевой пункт, скорость в пунктах/с)`.
  final void Function(double target, double velocity) onSettle;

  /// True между [start] и [end]/[cancel]: панель глушит тапы, которые
  /// жест завершает на виджете под пальцем, и играет «линзу».
  final ValueNotifier<bool> dragging = ValueNotifier<bool>(false);

  double _startPosition = 0;
  double _dragPx = 0;
  int _nearest = 0;
  bool _dragging = false;

  /// Ближайший пункт на момент последнего события жеста: точка возврата
  /// при [cancel].
  int get lastNearest => _nearest;

  void start({required double startPosition, required int nearest}) {
    _dragging = true;
    dragging.value = true;
    _startPosition = startPosition.clamp(0.0, upperBound);
    _dragPx = 0;
    _nearest = nearest;
    onPosition(_startPosition);
  }

  void update(double deltaDx, double slotWidth) {
    if (!_dragging || slotWidth <= 0) return;
    // Панель не скроллится: пункты стоят на местах, индикатор только
    // просматривает соседа, пока палец путешествует.
    _dragPx += deltaDx;
    final position = (_startPosition - _dragPx / slotWidth).clamp(
      0.0,
      upperBound,
    );
    onPosition(position);
    final nearest = position.round().clamp(0, upperBound.toInt());
    if (nearest != _nearest) {
      _nearest = nearest;
      onNearestChanged(nearest);
    }
  }

  void end(double velocityDx, double slotWidth) {
    if (!_dragging || slotWidth <= 0) return;
    _dragging = false;
    dragging.value = false;
    final draggedSlots = -_dragPx / slotWidth;
    final flingSlotsPerSecond = -velocityDx / slotWidth;
    // The base is the COMMITTED tab at drag start, not the live nearest:
    // one gesture moves at most one tab (the original strip contract).
    // The live nearest ([_nearest]) only drives the crossing haptics and
    // the cancel target — using it as the base would double-count a full
    // slot drag (nearest already advanced to the target, adding the step
    // again skipped one extra tab).
    var target = _startPosition;
    if (flingSlotsPerSecond.abs() > 1.5) {
      // Короткий быстрый flick: ровно один пункт по направлению скорости.
      target += flingSlotsPerSecond > 0 ? 1 : -1;
    } else if (draggedSlots.abs() > 0.5) {
      // Медленный drag: прилипаем к соседнему пункту за серединой слота.
      target += draggedSlots > 0 ? 1 : -1;
    }
    target = target.clamp(0.0, upperBound);
    onSettle(target, flingSlotsPerSecond);
  }

  void cancel() {
    if (!_dragging) return;
    _dragging = false;
    dragging.value = false;
    onSettle(_nearest.toDouble(), 0);
  }

  void dispose() {
    dragging.dispose();
  }
}
