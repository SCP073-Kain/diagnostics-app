import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// Desktop window-close guard for the critical firmware stage (navigation
/// spec, part 4): while [critical] is true the OS close request does not
/// destroy the window — the app shows its own confirmation dialog instead.
///
/// Desktop-only: on Android/iOS there is no window close and the guard is a
/// no-op, so tests and mobile runs are unaffected.
class WindowCloseGuard {
  WindowCloseGuard._();

  static final ValueNotifier<bool> critical = ValueNotifier<bool>(false);
  static bool _initialized = false;
  static bool _destroyAllowed = false;
  static Future<void> Function()? _onCloseRequested;

  /// Initializes the manager and installs the listener. Safe to call
  /// multiple times and on mobile (returns immediately). `setPreventClose`
  /// is toggled WITH the critical flag — a permanently-on guard would hang
  /// any normal app shutdown (found by the visual-regression drive).
  static Future<void> ensureInitialized({
    required Future<void> Function() onCloseRequested,
  }) async {
    if (_initialized || Platform.isAndroid || Platform.isIOS) return;
    _initialized = true;
    _onCloseRequested = onCloseRequested;
    await windowManager.ensureInitialized();
    windowManager.addListener(_Listener.instance);
    critical.addListener(_onCriticalChanged);
    await windowManager.setPreventClose(critical.value);
  }

  static Future<void> _onCriticalChanged() async {
    if (Platform.isAndroid || Platform.isIOS) return;
    await windowManager.setPreventClose(critical.value);
    if (!critical.value) _destroyAllowed = false;
  }

  /// Destroys the window unconditionally (the app decided to quit).
  static void destroy() {
    _destroyAllowed = true;
    windowManager.destroy();
  }
}

class _Listener extends WindowListener {
  static final _Listener instance = _Listener();

  @override
  void onWindowClose() async {
    if (WindowCloseGuard._destroyAllowed) {
      await windowManager.destroy();
      return;
    }
    if (!WindowCloseGuard.critical.value) {
      WindowCloseGuard.destroy();
      return;
    }
    // Critical stage: hand the decision to the app's own dialog.
    final callback = WindowCloseGuard._onCloseRequested;
    if (callback != null) {
      await callback();
    } else {
      // No dialog available (should not happen) — stay safe: do nothing.
    }
  }
}
