import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_dimens.dart';
import '../theme/design_tokens.dart';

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
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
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
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.isCompleted) return;
      final delayMs = math.min(
        widget.index * AppDimens.entranceStagger.inMilliseconds,
        AppDimens.entranceMaxDelay.inMilliseconds,
      );
      if (delayMs == 0) {
        _controller.forward();
      } else {
        _delay = Timer(Duration(milliseconds: delayMs), () {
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
