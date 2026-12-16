import 'package:flutter/widgets.dart';

/// In-app accessibility flags that extend the system settings.
///
/// Flutter does not expose the system "reduce transparency" switch, and the
/// in-app "reduce motion" toggle must combine with the system
/// `MediaQuery.disableAnimationsOf`, so both flags live here above the whole
/// interface. Motion helpers ([AppTokens.duration]/[AppTokens.curve]) and the
/// glass surfaces read this scope, never the raw preferences.
class AppAccessibility extends InheritedWidget {
  const AppAccessibility({
    required this.reduceMotion,
    required this.reduceTransparency,
    required super.child,
    super.key,
  });

  /// True when motion should collapse to short crossfades without springs
  /// and slides: the user's in-app toggle or the system "reduce motion".
  final bool reduceMotion;

  /// True when glass fills should thicken so text keeps its contrast over
  /// the backdrop; the blur itself stays in place.
  final bool reduceTransparency;

  static AppAccessibility? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppAccessibility>();

  static bool reduceMotionOf(BuildContext context) =>
      maybeOf(context)?.reduceMotion ?? false;

  static bool reduceTransparencyOf(BuildContext context) =>
      maybeOf(context)?.reduceTransparency ?? false;

  @override
  bool updateShouldNotify(AppAccessibility oldWidget) =>
      oldWidget.reduceMotion != reduceMotion ||
      oldWidget.reduceTransparency != reduceTransparency;
}
