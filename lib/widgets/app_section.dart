import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_accessibility.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme_colors.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import '../ui/motion/motion.dart';
import 'app_motion.dart' show AppPressScale;
import 'glass_surface.dart' show GlassModeScope, GlassSurfaceCard;

/// A reusable glass "window" section: the shared shell for every grouped
/// block of the app (device card, intake groups, the result block).
///
/// The shell follows the «Об устройстве» reference card (`GlassSurfaceCard`
/// with `LiquidGlassTheme.mediumRadius`): the mode is read from
/// [GlassModeScope] — never passed as a parameter — so `full`/`simplified`/
/// `frosted` render glass with a rim and `off` renders the opaque
/// `GlassTokens.offFill` + `offOutline` surface with identical geometry and
/// no blur. Switching modes never reflows the layout.
///
/// Inside a section there must be no "window in a window": only the [padding]
/// and thin [AppSection.rowDivider]s between rows. The section shows its
/// [title] whenever one is given; with `title == null` it is a pure shell
/// (the headerless «Результат» block).
///
/// Collapsing unloads content ([AppSection.unloadContent], on by default):
/// once the collapse animation finishes, the [child] leaves the tree
/// entirely — it is not built, painted or laid out, and the Tickers inside
/// it stop. Expanding mounts it again and starts the spring on the next
/// frame. Therefore **the child must be const-friendly and any field state
/// must live outside the section** (external `TextEditingController`s,
/// `ValueNotifier`s or parent state keyed by [id]); the section never
/// preserves child-internal state across a collapse/expand cycle. Pass
/// `--dart-define=SECTION_UNLOAD=false` to keep the child mounted at zero
/// height instead (the A/B performance comparison scheme).
///
/// State control: by default the section keeps its own state seeded by
/// [initiallyExpanded]. Pass [expanded] + [onToggle] to store the state
/// outside (per section [id] in the screen's State); while [expanded] is
/// non-null the section renders exactly that value and requests the next
/// one through [onToggle].
class AppSection extends StatefulWidget {
  const AppSection({
    required this.id,
    this.title,
    this.summary,
    required this.child,
    this.collapsible = false,
    this.initiallyExpanded = true,
    this.expanded,
    this.onToggle,
    this.padding = const EdgeInsets.all(AppTokens.space4),
    this.bodyPadding,
    this.flatSurface = false,
    this.surfaceColor,
    this.surfaceBorderColor,
    this.surfaceRadius,
    this.titleStyle,
    this.headerMinHeight,
    super.key,
  });

  /// Whether collapsing unloads the child from the tree.
  ///
  /// `true` (default): at zero height the child is removed entirely —
  /// nothing builds, paints or keeps Tickers alive. `false`
  /// (`--dart-define=SECTION_UNLOAD=false`): the collapse only clamps the
  /// visible height to zero and the child stays mounted — the comparison
  /// scheme for frame measurements.
  static const bool unloadContent = bool.fromEnvironment(
    'SECTION_UNLOAD',
    defaultValue: true,
  );

  /// Thin divider between rows inside a section. No nested cards, no extra
  /// surfaces — rows are separated by this hairline only.
  static const Widget rowDivider = Divider(
    height: AppTokens.space5,
    thickness: AppTokens.strokeThin,
  );

  /// Removes the primary focus when a section is collapsing, so a focused
  /// field inside the unloading content does not keep a dangling focus
  /// node. Safe to call from anywhere (no-op without a primary focus).
  static void dismissFocusOnCollapse(bool collapsing) {
    if (collapsing) FocusManager.instance.primaryFocus?.unfocus();
  }

  /// Stable identity of the section (e.g. the storage key of the state the
  /// caller keeps for it).
  final String id;

  /// Header title. When null the section is a pure shell without a header.
  final String? title;

  /// Muted secondary text on the header row (right of the title).
  final Widget? summary;

  /// Section content. Mounted/unmounted by the collapse machinery — keep it
  /// const-friendly and store field state outside (see the class docs).
  final Widget? child;

  /// Whether the header tap collapses/expands the content.
  final bool collapsible;

  /// Initial state of the internal (uncontrolled) expansion state.
  final bool initiallyExpanded;

  /// Controlled expansion state: when non-null the section shows exactly
  /// this value and keeps none of its own; taps request the next state
  /// through [onToggle]. When null the state is internal.
  final bool? expanded;

  /// Called on every header tap with the requested next state, in both
  /// controlled and uncontrolled mode.
  final ValueChanged<bool>? onToggle;

  /// Inner padding of the section (header and content), `space4` by default.
  final EdgeInsets padding;

  /// Optional override for body padding (defaults to `padding` with top 0
  /// when a header is present). Used only by opt-in flat layouts.
  final EdgeInsets? bodyPadding;

  /// When true, renders a plain flat card surface (single 1 px border, solid
  /// fill, no glass rim/sheen/shadow) instead of GlassSurfaceCard. Default
  /// false keeps every existing section unchanged.
  final bool flatSurface;
  final Color? surfaceColor;
  final Color? surfaceBorderColor;
  final double? surfaceRadius;
  final TextStyle? titleStyle;
  final double? headerMinHeight;

  @override
  State<AppSection> createState() => _AppSectionState();
}

class _AppSectionState extends State<AppSection>
    with SingleTickerProviderStateMixin {
  late bool _uncontrolledExpanded = widget.initiallyExpanded;

  bool get _isExpanded => widget.expanded ?? _uncontrolledExpanded;

  /// Whether the content is in the tree. With
  /// [AppSection.unloadContent] it is removed at zero height and mounted
  /// again before the expand animation starts.
  late bool _contentMounted = _isExpanded || !AppSection.unloadContent;

  /// Height factor driven by a spring (canon rule 3): a new target starts
  /// from the current value and velocity, so retargeting mid-animation is
  /// interruptible and never jumps.
  late final AnimationController _heightFactor = AnimationController.unbounded(
    vsync: this,
    value: _isExpanded ? 1 : 0,
  );
  SpringSimulation? _sim;

  @override
  void initState() {
    super.initState();
    _heightFactor.addStatusListener(_onHeightStatus);
  }

  void _onHeightStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _maybeUnload();
    }
  }

  void _maybeUnload() {
    if (!AppSection.unloadContent || !_contentMounted) return;
    if (!_isExpanded && _heightFactor.value < 0.001) {
      setState(() => _contentMounted = false);
    }
  }

  bool _reduceMotion(BuildContext context) =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _heightFactor.lastElapsedDuration;
    if (sim == null || elapsed == null || !_heightFactor.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  void _animateSpringTo(double target) {
    _sim = SpringSimulation(
      Motion.standard,
      _heightFactor.value,
      target,
      _currentVelocity(),
    );
    _heightFactor.animateWith(_sim!);
  }

  void _retarget() {
    final expand = _isExpanded;
    if (_reduceMotion(context)) {
      // No height animation: the height snaps, the crossfade carries the
      // change (canon rule 14).
      _sim = null;
      _heightFactor.stop();
      if (expand) {
        if (!_contentMounted) setState(() => _contentMounted = true);
        _heightFactor.value = 1;
      } else if (AppSection.unloadContent && _contentMounted) {
        // Full height while the fast fade-out plays; unload when the fade
        // ends (AnimatedOpacity.onEnd → _finishReducedCollapse).
        _heightFactor.value = 1;
      } else {
        _heightFactor.value = 0;
      }
      return;
    }
    if (expand && !_contentMounted) {
      // Mount first, start the spring on the next frame so the content
      // enters the layout at zero height before growing.
      setState(() => _contentMounted = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isExpanded && _contentMounted) _animateSpringTo(1);
      });
      return;
    }
    _animateSpringTo(expand ? 1 : 0);
  }

  void _finishReducedCollapse() {
    if (!mounted || _isExpanded || !_contentMounted) return;
    setState(() {
      if (AppSection.unloadContent) _contentMounted = false;
      _heightFactor.value = 0;
    });
  }

  void _toggle() {
    final next = !_isExpanded;
    AppSection.dismissFocusOnCollapse(!next);
    hapticSelectionClickAndroid();
    if (widget.expanded == null) {
      setState(() => _uncontrolledExpanded = next);
      _retarget();
    }
    widget.onToggle?.call(next);
  }

  @override
  void didUpdateWidget(AppSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldExpanded = oldWidget.expanded ?? _uncontrolledExpanded;
    if (_isExpanded != oldExpanded) _retarget();
  }

  @override
  void dispose() {
    _heightFactor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final header = _buildHeader(context);
    if (widget.flatSurface) {
      final theme = Theme.of(context);
      return Container(
        decoration: BoxDecoration(
          color: widget.surfaceColor ?? theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(widget.surfaceRadius ?? 16),
          border: Border.all(
            color:
                widget.surfaceBorderColor ??
                theme.colorScheme.onSurface.withValues(alpha: 0.10),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) header,
            if (widget.child != null) _buildBody(context, header != null),
          ],
        ),
      );
    }
    // The section card gets the shared hairline border token (opaque
    // `AppThemeColors.cardBorder`, ≥ 1.5:1 against the surface) on top of the
    // mode-specific glass shell; geometry and the glass materials stay as
    // resolved by [GlassSurfaceCard].
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
        border: Border.all(color: AppThemeColors.of(context).cardBorder),
      ),
      child: GlassSurfaceCard(
        mode: GlassModeScope.of(context),
        quality: LiquidGlassTheme.scrollingContentQuality,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) header,
            if (widget.child != null) _buildBody(context, header != null),
          ],
        ),
      ),
    );
  }

  Widget? _buildHeader(BuildContext context) {
    final title = widget.title;
    if (title == null) return null;
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final row = Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: widget.titleStyle ?? theme.textTheme.titleMedium,
          ),
        ),
        if (widget.summary != null) ...[
          const SizedBox(width: AppTokens.space2),
          // Muted summary on the secondary-text token (≥ 4.5:1 on every
          // surface). Callers pass a Flexible when the summary must share
          // the row width.
          DefaultTextStyle(
            style: (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
              color: tokens.secondaryText,
            ),
            child: widget.summary!,
          ),
        ],
        if (widget.collapsible) ...[
          const SizedBox(width: AppDimens.buttonGap),
          AnimatedRotation(
            turns: _isExpanded ? 0.5 : 0,
            duration: AppTokens.duration(context, AppDimens.rotationDuration),
            curve: AppTokens.curve(context, MotionCurves.move),
            child: Icon(
              Icons.expand_more,
              size: AppTokens.iconLg,
              color: tokens.secondaryText,
            ),
          ),
        ],
      ],
    );
    return Semantics(
      button: widget.collapsible,
      expanded: widget.collapsible ? _isExpanded : null,
      onTap: widget.collapsible ? _toggle : null,
      child: AppPressScale(
        enabled: widget.collapsible,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.collapsible ? _toggle : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: widget.headerMinHeight ?? AppTokens.touchTarget,
            ),
            child: Padding(padding: widget.padding, child: row),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, bool hasHeader) {
    final override = widget.bodyPadding;
    final p = widget.padding;
    final content = RepaintBoundary(
      child: Padding(
        padding:
            override ??
            EdgeInsets.fromLTRB(
              p.left,
              hasHeader ? 0 : p.top,
              p.right,
              p.bottom,
            ),
        child: widget.child,
      ),
    );
    if (!widget.collapsible) return content;
    if (!_contentMounted) return const SizedBox.shrink();
    final reduce = _reduceMotion(context);
    return AnimatedBuilder(
      animation: _heightFactor,
      child: IgnorePointer(
        ignoring: !_isExpanded,
        child: ExcludeSemantics(
          excluding: !_isExpanded,
          child: AnimatedOpacity(
            opacity: _isExpanded ? 1 : 0,
            duration: reduce
                ? MotionDurations.fast
                : AppTokens.duration(context, AppDimens.collapseFadeDuration),
            curve: AppTokens.curve(context, AppTokens.easeMove),
            onEnd: reduce && !_isExpanded ? _finishReducedCollapse : null,
            child: content,
          ),
        ),
      ),
      // Only height/opacity/transform animate; the blur sigma never does.
      builder: (context, child) {
        final factor = _heightFactor.value.clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: factor,
            child: Transform.translate(
              offset: Offset(0, (1 - factor) * AppTokens.space4),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
