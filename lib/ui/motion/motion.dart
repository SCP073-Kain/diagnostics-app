// Canonical motion tokens for the whole app, following the "fluid
// interfaces" canon (WWDC 2018) translated to Flutter. Duration and Curve
// literals used for UI motion are allowed only in this file.
//
// Dependencies: the standard Flutter SDK only.

import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Apple's spring parameters: dampingRatio (1.0 — critically damped, <1
/// bounces) and response in seconds (not a duration).
///
/// Conversion to SpringDescription at mass = 1:
///   stiffness = (2π / response)²
///   damping   = 4π · dampingRatio / response
SpringDescription appleSpring({
  required double dampingRatio,
  required double response,
}) {
  return SpringDescription(
    mass: 1,
    stiffness: math.pow(2 * math.pi / response, 2).toDouble(),
    damping: 4 * math.pi * dampingRatio / response,
  );
}

/// Spring presets.
abstract final class Motion {
  /// standard: critically damped, no bounce. The default for user-driven
  /// motion.
  static final SpringDescription standard = appleSpring(
    dampingRatio: 1.0,
    response: 0.4,
  );

  /// move: elements travelling between resting positions. No bounce.
  static final SpringDescription move = appleSpring(
    dampingRatio: 1.0,
    response: 0.4,
  );

  /// sheet: sheets. Bounce only when the gesture carried momentum.
  static final SpringDescription sheet = appleSpring(
    dampingRatio: 0.8,
    response: 0.3,
  );

  /// rotation: rotations. Bounce only after a fling.
  static final SpringDescription rotation = appleSpring(
    dampingRatio: 0.8,
    response: 0.4,
  );

  /// Tab indicator spring: follows the finger, then settles.
  /// Equivalent to dampingRatio ≈ 0.83, response ≈ 0.31 s.
  static const SpringDescription indicator = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 34,
  );

  /// Softer spring for sheets and dialogs.
  static const SpringDescription overlay = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 32,
  );

  /// press: scale feedback 0.97 over ~100 ms.
  static const double pressScale = 0.97;
  static const Duration pressDuration = Duration(milliseconds: 100);
}

/// Fixed durations for motion that does not touch a spring (entrance
/// stagger, screen transitions, collapse/expand). User-facing springs are
/// in [Motion].
abstract final class MotionDurations {
  const MotionDurations._();

  /// Response to a touch: press, highlight (≤120 ms).
  static const Duration instant = Duration(milliseconds: 90);

  /// Fast transition: small state changes, chips (150–200 ms).
  static const Duration fast = Duration(milliseconds: 160);

  /// Standard transition: tabs, overlays, panels (200–300 ms).
  static const Duration normal = Duration(milliseconds: 260);

  /// Large transition: screens, sheets (300–350 ms).
  static const Duration slow = Duration(milliseconds: 340);

  /// Screen-level tab transition.
  static const Duration screenTransition = Duration(milliseconds: 280);

  /// Release feedback (longer, so the bounce reads).
  static const Duration release = Duration(milliseconds: 320);

  /// Expand/collapse of a panel.
  static const Duration collapse = Duration(milliseconds: 500);

  /// Cross-fade inside an expanding panel.
  static const Duration collapseFade = Duration(milliseconds: 260);

  /// Chevron/indicator rotation.
  static const Duration rotation = Duration(milliseconds: 250);

  /// Collapse of the floating bottom bar into its bubble while the
  /// navigation drawer is open (see `AppCollapsingBottomBar`).
  static const Duration bottomBarCollapseDuration = Duration(milliseconds: 360);

  /// Expand of the bubble back into the full bar when the drawer closes
  /// (N-03: the only remaining collapse path — the manual fold is gone).
  /// Kept inside the 250–350 ms band agreed for the resolver refactor.
  static const Duration bottomBarExpandDuration = Duration(milliseconds: 300);

  /// Entrance stagger step.
  static const Duration stagger = Duration(milliseconds: 55);

  /// Entrance stagger cap.
  static const Duration entranceMaxDelay = Duration(milliseconds: 240);

  /// Cold-start intro sequence.
  static const Duration introSequence = Duration(milliseconds: 1300);

  /// Cold-start intro skip handover.
  static const Duration introSkip = Duration(milliseconds: 60);

  /// How long the undo toast stays on screen.
  static const Duration undoWindow = Duration(seconds: 5);

  /// Reduce-motion fallback duration.
  static const Duration reduced = Duration.zero;

  /// Computed entrance delay for element [index], capped by
  /// [entranceMaxDelay].
  static Duration staggerDelay(int index) => Duration(
    milliseconds: math.min(
      index * stagger.inMilliseconds,
      entranceMaxDelay.inMilliseconds,
    ),
  );
}

/// Easing curves for non-spring motion (entrances, painter easing). Names
/// mirror the intent: what the motion communicates, not the maths.
abstract final class MotionCurves {
  const MotionCurves._();

  /// Enter easing: decelerate, never linear.
  static const Curve enter = Curves.easeOutCubic;

  /// Exit easing.
  static const Curve exit = Curves.easeInCubic;

  /// For elements that move between two resting positions.
  static const Curve move = Curves.easeInOutCubic;

  /// Emphasised easing for large surfaces.
  static const Curve emphasised = Curves.easeInOutCubicEmphasized;

  /// Press feedback.
  static const Curve press = Curves.easeOutCubic;

  /// Release feedback (slight overshoot reads as spring-back).
  static const Curve pressRelease = Curves.easeOutBack;

  /// Reduce-motion fallback curve.
  static const Curve reduced = Curves.linear;

  /// Bottom-bar collapse into the bubble (drawer opening): ease-in-out.
  static const Curve bottomBarCollapseCurve = Curves.easeInOutCubic;

  /// Bottom-bar expand from the bubble (drawer closing): ease-out over the
  /// remaining distance, so the expansion starts fast and settles softly.
  static const Curve bottomBarExpandCurve = Curves.easeOutCubic;
}

/// Inertia projection: how far an element travels after release under
/// exponential decay (the Apple shape, not v²/(2·decel)).
///
/// rate 0.998 — ordinary scrolling; 0.99 — snappier.
double project(double vPxPerSec, [double rate = 0.998]) {
  return (vPxPerSec / 1000) * rate / (1 - rate);
}

/// Animation target: the snap point nearest to position + projected
/// velocity.
double snapByProjection({
  required double position,
  required double velocityPxPerSec,
  required List<double> snapPoints,
  double rate = 0.998,
}) {
  final projected = position + project(velocityPxPerSec, rate);
  double best = snapPoints.first;
  for (final point in snapPoints) {
    if ((point - projected).abs() < (best - projected).abs()) best = point;
  }
  return best;
}

/// Rubber-band edge: progressive resistance instead of a hard stop.
double rubberBand(double overshoot, double dimension, [double c = 0.55]) {
  return (1 - 1 / (overshoot * c / dimension + 1)) * dimension;
}

/// Velocity hand-off: relative velocity for APIs that expect a fraction of
/// the remaining distance per second (v — px/s).
double relativeVelocity(double vPxPerSec, double target, double current) {
  final distance = target - current;
  if (distance == 0) return 0;
  return vPxPerSec / distance;
}

/// Settle from the CURRENT value and velocity (interruptibility): always
/// start a new animation with this helper, never controller.forward().
void settleWithSpring({
  required AnimationController controller,
  required SpringDescription spring,
  required double target,
  double velocity = 0,
}) {
  controller.animateWith(
    SpringSimulation(spring, controller.value, target, velocity),
  );
}

/// The controller's velocity at the last moment (for intercepting an
/// animation).
double controllerVelocity(
  AnimationController controller,
  SpringSimulation simulation,
) {
  final elapsed = controller.lastElapsedDuration;
  if (elapsed == null || elapsed <= Duration.zero) return 0;
  return simulation.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
}

/// Frames — only through Ticker/Simulation.
typedef MotionClock = Ticker;

/// Haptic feedback, canon rule: multimodal response on mobile platforms
/// only (desktop builds have no meaningful vibrator and must not call it).
bool _isMobilePlatform() =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Light tick for selection/tab changes, paired with the visual change.
void hapticSelectionClick() {
  if (_isMobilePlatform()) HapticFeedback.selectionClick();
}

/// Selection tick for Android only. iOS keeps its own system feedback
/// (and [hapticSelectionClick] keeps its android+iOS gate for existing call
/// sites); desktop builds stay silent.
void hapticSelectionClickAndroid() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    HapticFeedback.selectionClick();
  }
}

/// Medium impact for entering a distinct mode or a key action.
void hapticMediumImpact() {
  if (_isMobilePlatform()) HapticFeedback.mediumImpact();
}
