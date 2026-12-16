import 'dart:async';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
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
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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

/// Tab/screen switcher that interrupts cleanly (canon rule 3): a new
/// switch starts from the current opacity and velocity-free spring state,
/// never discarding the visible page, and the slide direction follows the
/// tab order (canon rule 7).
class AppMotionSwitcher extends StatefulWidget {
  const AppMotionSwitcher({
    required this.index,
    required this.builder,
    super.key,
  });

  final int index;
  final Widget Function(BuildContext context, int index) builder;

  @override
  State<AppMotionSwitcher> createState() => _AppMotionSwitcherState();
}

class _AppMotionSwitcherState extends State<AppMotionSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late Widget _currentPage = widget.builder(context, widget.index);
  Widget? _outgoing;
  double _direction = 0;

  @override
  void didUpdateWidget(AppMotionSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = _currentPage;
    _currentPage = widget.builder(context, widget.index);
    if (widget.index == oldWidget.index) return;
    _direction = (widget.index - oldWidget.index).sign.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _outgoing = null;
      _progress.value = 1;
    } else {
      _outgoing = previous;
      _progress
          .animateWith(
            SpringSimulation(Motion.standard, _progress.value, 1, 0),
          )
          .whenComplete(() {
            if (mounted) setState(() => _outgoing = null);
          });
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _outgoing = null;
      _progress.value = 1;
      return _currentPage;
    }
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final v = _progress.value.clamp(0.0, 1.0);
        final out = _outgoing;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (out != null && v < 1)
              ExcludeSemantics(
                child: Opacity(
                  opacity: 1 - v,
                  child: Transform.translate(
                    offset: Offset(0, v * 0.025 * _direction),
                    child: out,
                  ),
                ),
              ),
            Opacity(
              opacity: v,
              child: Transform.translate(
                offset: Offset(0, (1 - v) * 0.025 * _direction),
                child: _currentPage,
              ),
            ),
          ],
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

class _AppAnimatedCollapseState extends State<AppAnimatedCollapse> {
  Widget? _lastExpandedChild;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : AppDimens.collapseDuration;
    if (widget.expanded) _lastExpandedChild = widget.child;
    final visibleChild = widget.expanded
        ? widget.child
        : _lastExpandedChild ?? widget.child;

    final animatedChild = Align(
      alignment: Alignment.topCenter,
      heightFactor: widget.expanded ? 1 : 0,
      child: IgnorePointer(
        ignoring: !widget.expanded,
        child: ExcludeSemantics(
          excluding: !widget.expanded,
          child: AnimatedOpacity(
            opacity: widget.expanded ? 1 : 0,
            duration: AppTokens.duration(
              context,
              AppDimens.collapseFadeDuration,
            ),
            curve: AppTokens.easeMove,
            child: Transform.scale(
              alignment: Alignment.topCenter,
              scaleY: widget.expanded ? 1 : 0.985,
              child: visibleChild,
            ),
          ),
        ),
      ),
    );

    return ClipRect(
      child: reduceMotion
          ? animatedChild
          : AnimatedSize(
              alignment: Alignment.topCenter,
              duration: duration,
              curve: AppTokens.easeEmphasised,
              child: animatedChild,
            ),
    );
  }
}

class AppExpandablePanel extends StatefulWidget {
  const AppExpandablePanel({
    required this.title,
    required this.child,
    this.subtitle,
    this.leading,
    this.trailing,
    this.initiallyExpanded = false,
    super.key,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final Widget child;
  final bool initiallyExpanded;

  @override
  State<AppExpandablePanel> createState() => _AppExpandablePanelState();
}

class _AppExpandablePanelState extends State<AppExpandablePanel> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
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
                            style:
                                Theme.of(context).textTheme.bodySmall ??
                                const TextStyle(),
                            child: widget.subtitle!,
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
                    turns: _expanded ? 0.5 : 0,
                    duration: AppTokens.duration(
                      context,
                      AppDimens.rotationDuration,
                    ),
                    child: const Icon(Icons.expand_more),
                  ),
                ],
              ),
            ),
          ),
        ),
        AppAnimatedCollapse(
          expanded: _expanded,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: widget.child,
          ),
        ),
      ],
    ),
  );
}
