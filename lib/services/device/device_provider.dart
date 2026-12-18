import '../../models/device.dart';

/// Provider abstraction (navigation spec 3.1): the UI never knows the
/// platform — it asks for the unified [DeviceStats] of a device identity.
abstract interface class DeviceProvider {
  /// Collects the statistics snapshot; null when the platform source is
  /// unavailable. Blocking work happens off the UI thread through the
  /// injected process runner with per-command timeouts.
  Future<DeviceStats?> stats(DeviceIdentity device);
}
