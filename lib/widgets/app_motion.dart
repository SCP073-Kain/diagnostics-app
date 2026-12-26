import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_accessibility.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme_colors.dart';
import '../theme/design_tokens.dart';
import '../ui/motion/motion.dart';

class AppPressScale extends StatefulWidget {
  const AppPressScale({required this.child, this.enabled = true, super.key});

  final Widget child;
  final bool enabled;

  @override
  State<AppPressScale> createState() => _AppPressScaleState();
}

class _AppPressScaleState extends State<AppPressScale> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    // A pointer-up/cancel can arrive after the card was scrolled out of the
    // lazy list and disposed; a defunct state must not rebuild.
    if (!mounted) return;
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        AppAccessibility.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && widget.enabled && !reduceMotion
          ? AppDimens.pressedScale
          : 1,
      duration: reduceMotion
          ? Duration.zero
          : _pressed
          ? AppDimens.pressDuration
          : AppDimens.releaseDuration,
      curve: _pressed ? MotionCurves.press : MotionCurves.pressRelease,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
        onPointerUp: widget.enabled ? (_) => _setPressed(false) : null,
        onPointerCancel: widget.enabled ? (_) => _setPressed(false) : null,
        child: widget.child,
      ),
    );
  }
}

/// Tab/screen switcher with an interactive horizontal page swipe.
///
/// A tap on a tab/sidebar row still switches programmatically (the new page
/// enters from the side of the destination and the old one leaves the other
/// way with a [Motion.standard] spring). A horizontal drag across the page
/// follows the finger («за пальцем»): the finger moving left reveals the
/// previous page, which slides in from the right — the side of the finger
/// travel — and the finger moving right reveals the next one in from the
/// left; it tracks the finger 1:1 and settles with the
/// release velocity. Programmatic transitions are unchanged.
/// [swipeOrder] defines the pages the
/// gesture may visit (the bottom bar's four tabs on narrow layouts, all five
/// sections on wide ones); when the current page is not in the order the
/// swipe is disabled, so the drawer-only «Устройство» page never becomes a
/// surprise stop on a phone.
class AppMotionSwitcher extends StatefulWidget {
  const AppMotionSwitcher({
    required this.index,
    required this.builder,
    this.swipeOrder = const <int>[],
    this.onIndexChanged,
    super.key,
  });

  final int index;
  final Widget Function(BuildContext context, int index) builder;
  final List<int> swipeOrder;
  final ValueChanged<int>? onIndexChanged;

  @override
  State<AppMotionSwitcher> createState() => _AppMotionSwitcherState();
}

class _AppMotionSwitcherState extends State<AppMotionSwitcher>
    with TickerProviderStateMixin {
  late final AnimationController _progress = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late Widget _currentPage = widget.builder(context, widget.index);
  Widget? _outgoing;
  Widget? _neighborPage;
  int? _neighborIndex;
  int? _committedIndex;
  double _direction = 0;
  double _width = 0;
  bool _dragging = false;
  int _dragGeneration = 0;

  bool _reduceMotion(BuildContext context) =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  bool get _canSwipe =>
      widget.onIndexChanged != null && widget.swipeOrder.contains(widget.index);

  int? _neighborFor(int direction) {
    if (widget.onIndexChanged == null) return null;
    final position = widget.swipeOrder.indexOf(widget.index);
    if (position < 0) return null;
    final target = position + direction;
    if (target < 0 || target >= widget.swipeOrder.length) return null;
    return widget.swipeOrder[target];
  }

  @override
  void didUpdateWidget(AppMotionSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_committedIndex != null) {
      if (widget.index == _committedIndex) {
        // The drag already showed the neighbour page; adopt the parent's
        // rebuilt page in place instead of starting a second transition.
        _currentPage = widget.builder(context, widget.index);
        _outgoing = null;
        _neighborPage = null;
        _neighborIndex = null;
        _committedIndex = null;
        _dragging = false;
        _dragGeneration++;
        _drag.stop();
        _drag.value = 0;
        _progress.stop();
        _progress.value = 1;
        return;
      }
      if (widget.index == oldWidget.index) return;
    }
    final previous = _currentPage;
    _currentPage = widget.builder(context, widget.index);
    if (widget.index == oldWidget.index) return;
    _dragging = false;
    _dragGeneration++;
    _drag.stop();
    _drag.value = 0;
    _neighborPage = null;
    _neighborIndex = null;
    _direction = (widget.index - oldWidget.index).sign.toDouble();
    _progress.stop();
    if (_reduceMotion(context)) {
      _outgoing = null;
      _progress.value = 1;
    } else {
      _outgoing = previous;
      // Start the new page off-screen/transparent and let the transition
      // carry it in. (Starting from the already-settled value 1 made the old
      // programmatic switch a no-op.)
      _progress.value = 0;
      _progress
          .animateTo(
            1,
            duration: MotionDurations.normal,
            curve: MotionCurves.enter,
          )
          .whenComplete(() {
            if (mounted) setState(() => _outgoing = null);
          });
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) {
    if (!_canSwipe) return;
    _dragging = true;
    _dragGeneration++;
    _drag.stop();
    _drag.value = 0;
    _neighborPage = null;
    _neighborIndex = null;
    _progress.stop();
    _progress.value = 1;
    _outgoing = null;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragging || _width <= 0) return;
    final next = _drag.value + details.delta.dx;
    final direction = next < 0 ? -1 : (next > 0 ? 1 : 0);
    if (direction == 0) {
      _drag.value = 0;
      return;
    }
    final neighbor = _neighborFor(direction);
    if (neighbor == null) {
      // Edge: no neighbouring page in this order — resist instead of
      // showing a dead page.
      _drag.value = (_drag.value + details.delta.dx * 0.22).clamp(
        -_width * 0.12,
        _width * 0.12,
      );
      return;
    }
    if (neighbor != _neighborIndex) {
      setState(() {
        _neighborIndex = neighbor;
        _neighborPage = widget.builder(context, neighbor);
      });
    }
    _drag.value = next.clamp(-_width, _width);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final width = _width;
    if (width <= 0) return;
    final velocity = details.velocity.pixelsPerSecond.dx;
    final drag = _drag.value;
    double? direction;
    if (drag.abs() >= width * 0.25) {
      direction = drag.sign;
    } else if (velocity.abs() >= 600) {
      direction = velocity.sign;
    }
    final neighbor = direction == null
        ? null
        : _neighborFor(direction < 0 ? -1 : 1);
    if (neighbor == null) {
      _settleDragTo(0, velocity: velocity);
      return;
    }
    if (neighbor != _neighborIndex) {
      // A fast flick can commit before the finger travelled far enough to
      // build the preview page.
      setState(() {
        _neighborIndex = neighbor;
        _neighborPage = widget.builder(context, neighbor);
      });
    }
    _settleDragTo(
      direction! < 0 ? -width : width,
      velocity: velocity,
      commitTo: neighbor,
    );
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _settleDragTo(0, velocity: 0);
  }

  void _settleDragTo(double target, {required double velocity, int? commitTo}) {
    final generation = ++_dragGeneration;
    if (_reduceMotion(context)) {
      _drag.stop();
      _drag.value = 0;
      if (commitTo != null) {
        _commitNeighbor(commitTo, generation);
      } else {
        setState(() {
          _neighborPage = null;
          _neighborIndex = null;
        });
      }
      return;
    }
    final sim = SpringSimulation(
      Motion.standard,
      _drag.value,
      target,
      velocity,
    );
    _drag.animateWith(sim).whenComplete(() {
      if (!mounted || generation != _dragGeneration) return;
      if (commitTo != null) {
        _commitNeighbor(commitTo, generation);
      } else {
        _drag.stop();
        _drag.value = 0;
        setState(() {
          _neighborPage = null;
          _neighborIndex = null;
        });
      }
    });
  }

  void _commitNeighbor(int target, int generation) {
    if (!mounted || generation != _dragGeneration) return;
    final page = _neighborPage;
    if (page == null) return;
    setState(() {
      _currentPage = page;
      _neighborPage = null;
      _neighborIndex = null;
      _committedIndex = target;
      _drag.stop();
      _drag.value = 0;
      _progress.stop();
      _progress.value = 1;
    });
    hapticSelectionClick();
    widget.onIndexChanged?.call(target);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion(context);
    final swipeEnabled = _canSwipe;
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: swipeEnabled ? _onDragStart : null,
          onHorizontalDragUpdate: swipeEnabled ? _onDragUpdate : null,
          onHorizontalDragEnd: swipeEnabled ? _onDragEnd : null,
          onHorizontalDragCancel: swipeEnabled ? _onDragCancel : null,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: Listenable.merge([_progress, _drag]),
              builder: (context, _) {
                final width = constraints.maxWidth;
                final drag = _drag.value;
                final neighbor = _neighborPage;
                if (!reduce && neighbor != null && drag.abs() > 0.01) {
                  final progress = (drag.abs() / width).clamp(0.0, 1.0);
                  // Finger-tracking geometry: drag < 0 means the finger went
                  // left, the current page slides out left (offset = drag)
                  // and the neighbour (previous) page enters from the right
                  // edge (width + drag) — the side of the finger travel.
                  // Do not invert — see «за пальцем» doc.
                  final neighborOffset = drag < 0
                      ? width + drag
                      : -width + drag;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Transform.translate(
                        offset: Offset(neighborOffset, 0),
                        child: Transform.scale(
                          scale: 0.975 + 0.025 * progress,
                          child: ExcludeSemantics(child: neighbor),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(drag, 0),
                        child: Transform.scale(
                          scale: 1 - 0.025 * progress,
                          child: _currentPage,
                        ),
                      ),
                    ],
                  );
                }
                if (reduce) return _currentPage;
                final v = _progress.value.clamp(0.0, 1.0);
                final out = _outgoing;
                final sign = _direction == 0 ? 1.0 : _direction;
                final travel = width * 0.16 * sign;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (out != null && v < 1)
                      ExcludeSemantics(
                        child: Opacity(
                          opacity: (1 - v).clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(-travel * v, 0),
                            child: Transform.scale(
                              scale: 1 - 0.015 * v,
                              child: out,
                            ),
                          ),
                        ),
                      ),
                    Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: Offset(travel * (1 - v), 0),
                        child: Transform.scale(
                          scale: 0.985 + 0.015 * v,
                          child: _currentPage,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Spring-driven numeric value for progress fills: retargeting starts from
/// the current value and inherits the current velocity (canon rule 3).
class AppSpringValue extends StatefulWidget {
  const AppSpringValue({
    required this.target,
    required this.builder,
    super.key,
  });

  final double target;
  final Widget Function(BuildContext context, double value) builder;

  @override
  State<AppSpringValue> createState() => _AppSpringValueState();
}

class _AppSpringValueState extends State<AppSpringValue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _value = AnimationController.unbounded(
    vsync: this,
  );
  SpringSimulation? _sim;

  @override
  void initState() {
    super.initState();
    // On mount the fill plays from zero, matching the previous
    // TweenAnimationBuilder entrance.
    _value.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _retarget(widget.target);
    });
  }

  @override
  void didUpdateWidget(AppSpringValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target != oldWidget.target) _retarget(widget.target);
  }

  void _retarget(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _sim = null;
      _value.value = target;
      return;
    }
    _sim = SpringSimulation(
      Motion.standard,
      _value.value,
      target,
      _currentVelocity(),
    );
    _value.animateWith(_sim!);
  }

  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _value.lastElapsedDuration;
    if (sim == null || elapsed == null || !_value.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _value,
    builder: (context, _) => widget.builder(context, _value.value),
  );
}

class AppEntrance extends StatefulWidget {
  const AppEntrance({required this.child, this.index = 0, super.key});
  final Widget child;
  final int index;

  @override
  State<AppEntrance> createState() => _AppEntranceState();
}

class _AppEntranceState extends State<AppEntrance>
    with SingleTickerProviderStateMixin {
  static const _duration = AppTokens.motionSlow;
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
    _opacity = CurvedAnimation(parent: _controller, curve: MotionCurves.enter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.isCompleted) return;
      final delay = MotionDurations.staggerDelay(widget.index);
      if (delay == Duration.zero) {
        _controller.forward();
      } else {
        _delay = Timer(delay, () {
          if (mounted) _controller.forward();
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _delay?.cancel();
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _opacity,
      child: widget.child,
      builder: (context, child) {
        final value = _opacity.value;
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 12),
            child: child,
          ),
        );
      },
    ),
  );
}

class AppAnimatedCollapse extends StatefulWidget {
  const AppAnimatedCollapse({
    required this.expanded,
    required this.child,
    super.key,
  });

  final bool expanded;
  final Widget child;

  @override
  State<AppAnimatedCollapse> createState() => _AppAnimatedCollapseState();
}

class _AppAnimatedCollapseState extends State<AppAnimatedCollapse>
    with SingleTickerProviderStateMixin {
  /// Height factor driven by a spring (canon rule 3): a new target starts
  /// from the current value and velocity, so retargeting mid-animation is
  /// interruptible.
  late final AnimationController _heightFactor = AnimationController.unbounded(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );
  SpringSimulation? _sim;
  Widget? _lastExpandedChild;

  bool _reduceMotion(BuildContext context) =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _heightFactor.lastElapsedDuration;
    if (sim == null || elapsed == null || !_heightFactor.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  void _retarget() {
    final target = widget.expanded ? 1.0 : 0.0;
    if (_reduceMotion(context)) {
      // Short crossfade, no spring: quick non-bouncy collapse/expand.
      _sim = null;
      _heightFactor.animateTo(
        target,
        duration: MotionDurations.fast,
        curve: MotionCurves.reduced,
      );
      return;
    }
    _sim = SpringSimulation(
      Motion.standard,
      _heightFactor.value,
      target,
      _currentVelocity(),
    );
    _heightFactor.animateWith(_sim!);
  }

  @override
  void didUpdateWidget(AppAnimatedCollapse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != oldWidget.expanded) _retarget();
  }

  @override
  void dispose() {
    _heightFactor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = _reduceMotion(context);
    if (widget.expanded) _lastExpandedChild = widget.child;
    final visibleChild = widget.expanded
        ? widget.child
        : _lastExpandedChild ?? widget.child;

    return ClipRect(
      child: AnimatedBuilder(
        animation: _heightFactor,
        child: IgnorePointer(
          ignoring: !widget.expanded,
          child: ExcludeSemantics(
            excluding: !widget.expanded,
            child: AnimatedOpacity(
              opacity: widget.expanded ? 1 : 0,
              // Reduce motion keeps a short crossfade instead of an instant
              // cut, but never a spring.
              duration: reduceMotion
                  ? MotionDurations.fast
                  : AppTokens.duration(context, AppDimens.collapseFadeDuration),
              curve: AppTokens.easeMove,
              child: Transform.scale(
                alignment: Alignment.topCenter,
                scaleY: widget.expanded ? 1 : 0.985,
                child: visibleChild,
              ),
            ),
          ),
        ),
        builder: (context, child) => Align(
          alignment: Alignment.topCenter,
          heightFactor: _heightFactor.value.clamp(0.0, 1.0),
          child: child,
        ),
      ),
    );
  }
}

class AppExpandablePanel extends StatefulWidget {
  const AppExpandablePanel({
    required this.title,
    required this.child,
    this.subtitle,
    this.summary,
    this.leading,
    this.trailing,
    this.initiallyExpanded = false,
    this.expanded,
    this.onChanged,
    this.panelKey,
    this.headerPadding,
    this.contentPadding,
    this.headerMinHeight,
    this.backgroundColor,
    this.borderColor,
    this.flatSurface = false,
    super.key,
  });

  final Widget title;
  final Widget? subtitle;

  /// Optional summary widget shown in the header under the title (and the
  /// subtitle); the panel renders it as secondary text.
  final Widget? summary;
  final Widget? leading;
  final Widget? trailing;
  final Widget child;
  final bool initiallyExpanded;

  /// Controlled mode: when non-null the panel shows exactly this state and
  /// keeps none of its own; taps request the next state through [onChanged].
  /// When null the panel stays uncontrolled (internal state, see
  /// [initiallyExpanded]).
  final bool? expanded;

  /// Called on every header tap with the requested next state, in both
  /// controlled and uncontrolled mode.
  final ValueChanged<bool>? onChanged;

  /// Key for the collapsible area, e.g. a ValueKey by group id, so content
  /// stays addressable when the panel sits inside a keyed list.
  final Key? panelKey;
  final EdgeInsets? headerPadding;
  final EdgeInsets? contentPadding;
  final double? headerMinHeight;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool flatSurface;

  @override
  State<AppExpandablePanel> createState() => _AppExpandablePanelState();
}

class _AppExpandablePanelState extends State<AppExpandablePanel> {
  late bool _expanded = widget.initiallyExpanded;

  bool get _isExpanded => widget.expanded ?? _expanded;

  void _toggle() {
    final next = !_isExpanded;
    hapticSelectionClickAndroid();
    if (widget.expanded == null) setState(() => _expanded = next);
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeColors.of(context);
    final bodySmall = theme.textTheme.bodySmall ?? const TextStyle();
    // Panel chrome follows the theme tokens: opaque container fill, hairline
    // border and secondary text from [AppThemeColors] (never a translucent
    // surface that lets the page read through).
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      side: BorderSide(
        color: widget.borderColor ?? tokens.cardBorder,
        width: 1,
      ),
    );
    return Card(
      color: widget.backgroundColor ?? scheme.surfaceContainerLow,
      elevation: widget.flatSurface ? 0 : null,
      shadowColor: widget.flatSurface ? Colors.transparent : null,
      surfaceTintColor: widget.flatSurface ? Colors.transparent : null,
      margin: widget.flatSurface ? EdgeInsets.zero : null,
      clipBehavior: widget.flatSurface ? Clip.antiAlias : Clip.none,
      shape: shape,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _isExpanded,
            child: AppPressScale(
              child: InkWell(
                onTap: _toggle,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: widget.headerMinHeight ?? AppTokens.touchTarget,
                  ),
                  child: Padding(
                    padding: widget.headerPadding ?? const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        if (widget.leading != null) ...[
                          widget.leading!,
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              widget.title,
                              if (widget.subtitle != null) ...[
                                const SizedBox(height: 4),
                                DefaultTextStyle(
                                  style: bodySmall.copyWith(
                                    color: tokens.secondaryText,
                                  ),
                                  child: widget.subtitle!,
                                ),
                              ],
                              if (widget.summary != null) ...[
                                const SizedBox(height: 4),
                                DefaultTextStyle(
                                  style: bodySmall.copyWith(
                                    color: tokens.secondaryText,
                                  ),
                                  child: widget.summary!,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.trailing != null) ...[
                          const SizedBox(width: 8),
                          widget.trailing!,
                        ],
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0,
                          duration: AppTokens.duration(
                            context,
                            AppDimens.rotationDuration,
                          ),
                          child: Icon(
                            Icons.expand_more,
                            color: tokens.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AppAnimatedCollapse(
            key: widget.panelKey,
            expanded: _isExpanded,
            child: Padding(
              padding:
                  widget.contentPadding ??
                  const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}
