import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/physics.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';
import '../../ui/motion/motion.dart';
import '../glass_surface.dart';

/// Shared container for every overlay in the app.
///
/// All dialogs, sheets, menus and toasts are built on this widget, so they
/// share one radius, material, rim, shadow, padding and type scale. The
/// material follows the active glass mode, but the look stays the same.
///
/// Overlays are [GlassSurface.panel]s: dialog text sits on the dense panel
/// fill, and the page behind the barrier stays blurred texture, not readable
/// content.
class OverlaySurface extends StatelessWidget {
  const OverlaySurface({
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.space5),
    this.borderRadius = AppTokens.radiusXl,
    this.maxWidth = 420,
    this.maxHeightFactor = 0.8,
    this.alignment = Alignment.center,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double maxWidth;
  final double maxHeightFactor;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final mode = GlassModeScope.of(context);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: size.height * maxHeightFactor,
      ),
      child: GlassSurface(
        mode: mode,
        quality: LiquidGlassTheme.maxQuality(mode, defaultTargetPlatform),
        borderRadius: borderRadius,
        shadow: true,
        panel: true,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Title row shared by dialogs and sheets.
class OverlayHeader extends StatelessWidget {
  const OverlayHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleLarge),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppTokens.space1),
                Text(subtitle!, style: theme.textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppTokens.space2),
          trailing!,
        ],
      ],
    );
  }
}

/// Soft fade at the top and bottom of a scrollable area inside an overlay.
///
/// Clipped content dissolves instead of stopping at a hard line (the cut-off
/// word bug in the updates dialog). The mask is destination-out, so the panel
/// fill stays untouched behind the content.
class OverlayScrollFade extends StatelessWidget {
  const OverlayScrollFade({required this.child, super.key});

  final Widget child;

  /// Height of each fade band.
  static const double fadeHeight = 24;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 0.06, 0.94, 1],
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: fadeHeight / 2),
        child: child,
      ),
    );
  }
}

/// Action row for dialogs: secondary actions first, primary last.
class OverlayActions extends StatelessWidget {
  const OverlayActions({required this.actions, super.key});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppTokens.space5),
    child: Wrap(
      alignment: WrapAlignment.end,
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      children: actions,
    ),
  );
}

/// Shows [child] as a modal with a scrim, scale/fade transition, focus trap
/// and barrier dismissal.
Future<T?> showAppModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel:
        MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppTokens.scrim(Theme.of(context).brightness),
    transitionDuration: AppTokens.duration(context, AppTokens.motionNormal),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppTokens.easeEnter,
        reverseCurve: AppTokens.easeExit,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Confirmation dialog with an optional destructive style.
Future<bool> showAppConfirm({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'OK',
  String? cancelLabel,
  bool destructive = false,
  IconData? icon,
}) async {
  final result = await showAppModal<bool>(
    context: context,
    builder: (dialogContext) => _ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      icon: icon,
    ),
  );
  return result ?? false;
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String? cancelLabel;
  final bool destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppTokens.space5),
      child: OverlaySurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeader(
              title: title,
              trailing: icon == null
                  ? null
                  : Icon(
                      icon,
                      color: destructive
                          ? AppTokens.danger(brightness)
                          : null,
                    ),
            ),
            const SizedBox(height: AppTokens.space3),
            Text(message, style: Theme.of(context).textTheme.bodyLarge),
            OverlayActions(
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    cancelLabel ?? AppLocalizations.of(context).actionCancel,
                  ),
                ),
                FilledButton(
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: AppTokens.danger(brightness),
                          foregroundColor: AppTokens.onColor(
                            AppTokens.danger(brightness),
                          ),
                        )
                      : null,
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(confirmLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet built on the shared surface.
///
/// The surface supports grab-and-throw dismissal: it follows the finger 1:1
/// from the grab point, an upward pull meets rubber-band resistance, and on
/// release the finger's velocity hands off into a spring that either settles
/// the sheet back or carries it off-screen and closes the route. Inner
/// scrollables keep winning the gesture arena while they can scroll, so
/// dragging the content scrolls the list and dragging the chrome moves the
/// sheet.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppTokens.scrim(Theme.of(context).brightness),
    transitionDuration: AppTokens.duration(context, AppTokens.motionNormal),
    pageBuilder: (sheetContext, _, _) {
      final media = MediaQuery.of(sheetContext);
      // Keep the sheet inside the visible area above the keyboard and the
      // system navigation bar.
      final available = media.size.height -
          media.viewInsets.bottom -
          media.padding.top -
          AppTokens.space6;
      return Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppTokens.space3,
            AppTokens.space3,
            AppTokens.space3,
            AppTokens.space3 + media.viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 520,
                maxHeight: available.clamp(200.0, media.size.height),
              ),
              child: _DraggableSheet(
                onDismiss: () => Navigator.of(sheetContext).pop(),
                child: OverlaySurface(
                  borderRadius: AppTokens.radiusXl,
                  maxHeightFactor: 1,
                  child: builder(sheetContext),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (sheetContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppTokens.easeEnter,
        reverseCurve: AppTokens.easeExit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          // Canon rule 7: the sheet enters from the bottom edge of the
          // screen — the same path the grab-and-throw dismissal uses.
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Grab-and-throw dismissal for a bottom sheet.
///
/// Canon: the sheet follows the finger 1:1 (the grab point never jumps), a
/// release always resolves to a meaningful outcome (dismiss or settle back)
/// chosen by inertia projection, and the finger's velocity hands off into
/// the spring. Regrabbing a settling or closing sheet stops the spring and
/// continues from the current offset, so the motion is fully interruptible.
class _DraggableSheet extends StatefulWidget {
  const _DraggableSheet({required this.onDismiss, required this.child});

  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_DraggableSheet> createState() => _DraggableSheetState();
}

class _DraggableSheetState extends State<_DraggableSheet>
    with SingleTickerProviderStateMixin {
  /// Unbounded: the dismissal spring drives the offset beyond the screen.
  late final AnimationController _settle = AnimationController.unbounded(
    vsync: this,
  );
  double _offset = 0;
  double _offsetAtGrab = 0;
  double _grabDy = 0;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      if (mounted) setState(() => _offset = _settle.value);
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  double get _sheetHeight => context.size?.height ?? 1;

  void _grab(Offset localPosition) {
    // Interrupt any running settle (including a closing sheet): the finger
    // takes over from the current offset and velocity is discarded.
    _settle.stop();
    _dismissing = false;
    _offsetAtGrab = _offset;
    _grabDy = localPosition.dy;
  }

  void _update(Offset localPosition) {
    final raw = _offsetAtGrab + (localPosition.dy - _grabDy);
    // 1:1 downward (heading to dismissal); rubber-band resistance upward,
    // since the sheet cannot grow past its top edge.
    setState(() {
      _offset = raw < 0 ? -rubberBand(-raw, _sheetHeight) : raw;
    });
  }

  void _release(DragEndDetails details) {
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_offset > _sheetHeight * 0.3) {
        widget.onDismiss();
      } else {
        setState(() => _offset = 0);
      }
      return;
    }
    final v = details.velocity.pixelsPerSecond.dy;
    final projected = _offset + project(v);
    // Dismiss when inertia projects past mid-sheet, or when a slow drag
    // carried the sheet a third of the way down; otherwise settle back.
    final dismiss =
        projected > _sheetHeight * 0.5 || (_offset > _sheetHeight * 0.3 && v >= 0);
    if (dismiss) {
      _dismissing = true;
      // Spring fully off-screen first, then close the route: at pop time the
      // sheet is already outside the viewport, so the route's reverse
      // transition reads as the scrim fading away, and the exit path stays
      // symmetric with the grab.
      _settle
          .animateWith(
            SpringSimulation(
              Motion.sheet,
              _offset,
              _sheetHeight + MediaQuery.paddingOf(context).bottom + 120,
              v,
            ),
          )
          .whenComplete(() {
            if (mounted && _dismissing) widget.onDismiss();
          });
    } else {
      // Bounce is appropriate here: the release carries the finger's
      // inertia.
      settleWithSpring(
        controller: _settle,
        spring: Motion.sheet,
        target: 0,
        velocity: v,
      );
    }
  }

  void _cancel() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _offset = 0);
    } else {
      settleWithSpring(
        controller: _settle,
        spring: Motion.standard,
        target: 0,
        velocity: 0,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onVerticalDragStart: (details) => _grab(details.localPosition),
      onVerticalDragUpdate: (details) => _update(details.localPosition),
      onVerticalDragEnd: _release,
      onVerticalDragCancel: _cancel,
      child: AnimatedBuilder(
        animation: _settle,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, _offset), child: child),
        child: widget.child,
      ),
    );
  }
}

/// One row inside a select sheet or menu.
class OverlayOption {
  const OverlayOption({
    required this.value,
    required this.label,
    this.icon,
    this.selected = false,
  });

  final String value;
  final String label;
  final IconData? icon;
  final bool selected;
}

/// Selection list used instead of a system dropdown or picker.
Future<String?> showAppSelect({
  required BuildContext context,
  required String title,
  required List<OverlayOption> options,
  String? cancelLabel,
}) {
  return showAppSheet<String>(
    context: context,
    builder: (sheetContext) => _SelectSheet(
      title: title,
      options: options,
      cancelLabel: cancelLabel,
    ),
  );
}

class _SelectSheet extends StatelessWidget {
  const _SelectSheet({
    required this.title,
    required this.options,
    this.cancelLabel,
  });

  final String title;
  final List<OverlayOption> options;
  final String? cancelLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverlayHeader(title: title),
        const SizedBox(height: AppTokens.space3),
        Flexible(
          child: OverlayScrollFade(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, index) {
                final option = options[index];
                return Semantics(
                  selected: option.selected,
                  button: true,
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                    ),
                    leading: option.icon == null ? null : Icon(option.icon),
                    title: Text(option.label),
                    trailing: option.selected
                        ? Icon(Icons.check, color: scheme.primary)
                        : null,
                    onTap: () => Navigator.of(context).pop(option.value),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space2),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              cancelLabel ?? AppLocalizations.of(context).actionCancel,
            ),
          ),
        ),
      ],
    );
  }
}

/// Form field that opens the shared select sheet instead of a system menu.
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
    this.enabled = true,
    this.icon,
    super.key,
  });

  final String label;
  final String value;
  final List<OverlayOption> options;
  final ValueChanged<String?> onChanged;
  final String? hint;
  final bool enabled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = options.where((option) => option.value == value);
    final display = selected.isEmpty
        ? (hint ?? label)
        : selected.first.label;

    return Semantics(
      button: true,
      label: '$label: $display',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        onTap: enabled
            ? () async {
                final result = await showAppSelect(
                  context: context,
                  title: label,
                  options: options,
                );
                if (result != null) onChanged(result);
              }
            : null,
        child: InputDecorator(
          isEmpty: false,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: icon == null ? null : Icon(icon),
            suffixIcon: const Icon(Icons.expand_more),
            enabled: enabled,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space3,
              vertical: AppTokens.space3,
            ),
          ),
          child: Text(
            display,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: selected.isEmpty
                  ? scheme.onSurfaceVariant
                  : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// Accordion section built on the shared surface, replacing ExpansionTile.
class AppExpansionSection extends StatefulWidget {
  const AppExpansionSection({
    required this.title,
    required this.child,
    this.subtitle,
    this.initiallyExpanded = false,
    this.leading,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final bool initiallyExpanded;
  final Widget? leading;
  final Widget? trailing;

  @override
  State<AppExpansionSection> createState() => _AppExpansionSectionState();
}

class _AppExpansionSectionState extends State<AppExpansionSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = AppTokens.duration(context, AppTokens.motionNormal);
    return Semantics(
      button: true,
      expanded: _expanded,
      label: widget.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space2,
                vertical: AppTokens.space3,
              ),
              child: Row(
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: AppTokens.space3),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: theme.textTheme.titleMedium),
                        if (widget.subtitle != null)
                          Text(
                            widget.subtitle!,
                            style: theme.textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  if (widget.trailing != null) widget.trailing!,
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: duration,
                    curve: AppTokens.easeEnter,
                    child: const Icon(
                      Icons.expand_more,
                      size: AppTokens.iconLg,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.only(
                left: AppTokens.space2,
                right: AppTokens.space2,
                bottom: AppTokens.space3,
              ),
              child: widget.child,
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: duration,
            sizeCurve: AppTokens.easeMove,
          ),
        ],
      ),
    );
  }
}

/// Toast with an optional undo action, replacing SnackBar.
class AppToast {
  const AppToast._();

  static OverlayEntry? _current;

  static void show(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    _current?.remove();
    // The navigator context sits above its own Overlay, so resolve the
    // overlay through the navigator instead of Overlay.maybeOf.
    final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay ??
        Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final brightness = Theme.of(context).brightness;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (toastContext) => Positioned(
        left: AppTokens.space4,
        right: AppTokens.space4,
        bottom: MediaQuery.viewInsetsOf(toastContext).bottom + AppTokens.space8,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _ToastCard(
                message: message,
                actionLabel: actionLabel,
                onAction: onAction,
                brightness: brightness,
                onDismissed: () {
                  if (_current == entry) _current = null;
                  entry.remove();
                },
                duration: duration ?? AppTokens.undoWindow,
              ),
            ),
          ),
        ),
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static void hide() {
    _current?.remove();
    _current = null;
  }
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({
    required this.message,
    required this.brightness,
    required this.onDismissed,
    required this.duration,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final Brightness brightness;
  final VoidCallback onDismissed;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppTokens.motionFast,
  )..forward();
  late final Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    _controller.reverse().whenComplete(widget.onDismissed);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FadeTransition(
      opacity: _controller,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.2),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: _controller, curve: AppTokens.easeEnter),
        ),
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space4,
              vertical: AppTokens.space2,
            ),
            decoration: BoxDecoration(
              color: widget.brightness == Brightness.dark
                  ? scheme.surfaceContainerHighest
                  : scheme.inverseSurface,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              boxShadow: AppTokens.shadowOverlay(widget.brightness),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppTokens.space2,
                    ),
                    child: Text(
                      widget.message,
                      style: TextStyle(
                        color: widget.brightness == Brightness.dark
                            ? scheme.onSurface
                            : scheme.onInverseSurface,
                      ),
                    ),
                  ),
                ),
                if (widget.actionLabel != null)
                  TextButton(
                    onPressed: () {
                      widget.onAction?.call();
                      _dismiss();
                    },
                    child: Text(widget.actionLabel!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Month calendar used instead of the system date picker.
///
/// Returns the picked date or `null` when cancelled. Week starts on Monday,
/// which matches the Russian locale used by the app.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  String? title,
}) {
  return showAppModal<DateTime>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppTokens.space5),
      child: OverlaySurface(
        maxWidth: 380,
        child: _Calendar(
          initialDate: initialDate,
          firstDate: firstDate,
          lastDate: lastDate,
          title: title,
        ),
      ),
    ),
  );
}

class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.initialDate,
    required this.title,
    this.firstDate,
    this.lastDate,
  });

  final DateTime initialDate;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? title;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  /// `января 2026` / `January 2026`, with the month in the right case.
  String _monthLabel(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final month = intl.DateFormat.MMMM(locale).format(_visibleMonth);
    return '$month ${_visibleMonth.year}';
  }

  /// Short weekday headers, Monday first, in the current locale.
  List<String> _weekdayLabels(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final format = intl.DateFormat.E(locale);
    // 2024-01-01 is a Monday, so the first seven days are Mon..Sun.
    return [
      for (var day = 0; day < 7; day++)
        format.format(DateTime(2024, 1, 1 + day)),
    ];
  }

  late DateTime _visibleMonth = DateTime(
    widget.initialDate.year,
    widget.initialDate.month,
  );
  late DateTime _selected = DateTime(
    widget.initialDate.year,
    widget.initialDate.month,
    widget.initialDate.day,
  );

  bool _isEnabled(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    final first = widget.firstDate;
    final last = widget.lastDate;
    if (first != null && date.isBefore(DateTime(first.year, first.month, first.day))) {
      return false;
    }
    if (last != null && date.isAfter(DateTime(last.year, last.month, last.day))) {
      return false;
    }
    return true;
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + delta,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstWeekday = DateTime(
      _visibleMonth.year,
      _visibleMonth.month,
      1,
    ).weekday;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final leading = firstWeekday - 1;
    final cells = <Widget>[];
    for (var index = 0; index < leading; index++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(_visibleMonth.year, _visibleMonth.month, day);
      final enabled = _isEnabled(date);
      final isSelected =
          date.year == _selected.year &&
          date.month == _selected.month &&
          date.day == _selected.day;
      cells.add(
        Semantics(
          button: true,
          selected: isSelected,
          label:
              '${intl.DateFormat.MMMM(Localizations.localeOf(context).toLanguageTag()).format(_visibleMonth)} $day',
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
            onTap: enabled ? () => setState(() => _selected = date) : null,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? scheme.primary : null,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$day',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: !enabled
                      ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                      : isSelected
                      ? scheme.onPrimary
                      : scheme.onSurface,
                  fontWeight: isSelected
                      ? AppTokens.weightSemibold
                      : AppTokens.weightRegular,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverlayHeader(
          title: widget.title ?? AppLocalizations.of(context).calendarTitle,
        ),
        const SizedBox(height: AppTokens.space3),
        Row(
          children: [
            IconButton(
              tooltip: AppLocalizations.of(context).calendarPrevMonth,
              onPressed: () => _shiftMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                _monthLabel(context),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: AppLocalizations.of(context).calendarNextMonth,
              onPressed: () => _shiftMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space2),
        Row(
          children: [
            for (final label in _weekdayLabels(context))
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.space1),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppTokens.space1,
          crossAxisSpacing: AppTokens.space1,
          children: cells,
        ),
        OverlayActions(
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppLocalizations.of(context).actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_selected),
              child: Text(AppLocalizations.of(context).calendarPick),
            ),
          ],
        ),
      ],
    );
  }
}
