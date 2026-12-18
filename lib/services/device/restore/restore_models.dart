import 'package:flutter/foundation.dart';

/// Restore mode per the navigation spec: keep user data or erase.
enum RestoreMode { update, erase }

/// Linear stages of `idevicerestore`, mapped from its stdout markers.
enum RestorePhase {
  idle,
  checkingVersion,
  awaitingConfirm,
  preparing,
  downloading,
  verifying,
  enteringRecovery,
  extracting,
  restoring,
  updatingBaseband,
  finishing,
  done,
  cancelled,
  failed,
}

extension RestorePhaseX on RestorePhase {
  /// Cancel is only allowed while nothing has been written to the device
  /// (navigation spec): once the filesystem restore begins, killing the
  /// process can leave the phone unbootable.
  bool get canCancel => switch (this) {
    RestorePhase.downloading ||
    RestorePhase.verifying ||
    RestorePhase.enteringRecovery ||
    RestorePhase.preparing ||
    RestorePhase.checkingVersion ||
    RestorePhase.awaitingConfirm ||
    RestorePhase.idle => true,
    _ => false,
  };

  /// The app-close warning (spec: protect the user from losing the phone).
  bool get critical => switch (this) {
    RestorePhase.extracting ||
    RestorePhase.restoring ||
    RestorePhase.updatingBaseband ||
    RestorePhase.finishing => true,
    _ => false,
  };

  bool get terminal =>
      this == RestorePhase.done ||
      this == RestorePhase.cancelled ||
      this == RestorePhase.failed;
}

/// One parsed version Apple currently signs (spec: show only signed ones).
@immutable
class FirmwareVersion {
  const FirmwareVersion({required this.version, this.build, this.url});

  final String version;
  final String? build;
  final String? url;

  @override
  String toString() => build == null ? version : '$version ($build)';
}

/// A typed restore failure: the UI maps [kind] to a clear message plus
/// recommendations instead of surfacing raw tool output.
enum RestoreErrorKind {
  signingRefused,
  usbLost,
  networkError,
  deviceNotFound,
  generic,
}

@immutable
class RestoreFailure {
  const RestoreFailure(this.kind, {this.detail});

  final RestoreErrorKind kind;
  final String? detail;
}
