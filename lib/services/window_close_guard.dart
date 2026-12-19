import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// Desktop window-close guard for the critical firmware stage (navigation
/// spec, part 4): while [critical] is true the OS close request does not
/// destroy the window — the app shows its own confirmation dialog instead.
///
/// Degrades to a no-op wherever the window_manager plugin has no
/// implementation (mobile, tests): the app keeps working, just without the
/// close interception.
class WindowCloseGuard {
  WindowCloseGuard._();

  static final ValueNotifier<bool> critical = ValueNotifier<bool>(false);
  static bool _initialized = false;
  static bool _active = false;
  static bool _destroyAllowed = false;
  static Future<void> Function()? _onCloseRequested;

  /// Initializes the manager and installs the listener. Safe to call
  /// multiple times.
  static Future<void> ensureInitialized({
    required Future<void> Function() onCloseRequested,
  }) async {
    if (_initialized) return;
    _initialized = true;
    _onCloseRequested = onCloseRequested;
    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(_Listener.instance);
      await windowManager.setPreventClose(critical.value);
      critical.addListener(_onCriticalChanged);
      _active = true;
    } on MissingPluginException {
      // No window_manager implementation in this build/test.
    } on Object {
      // The guard must never break the app startup.
    }
  }

  static Future<void> _onCriticalChanged() async {
    if (!_active) return;
    try {
      await windowManager.setPreventClose(critical.value);
      if (!critical.value) _destroyAllowed = false;
    } on Object {
      // Ignore: worst case the close interception is one event late.
    }
  }

  /// Destroys the window unconditionally (the app decided to quit).
  static void destroy() {
    if (!_active) return;
    _destroyAllowed = true;
    windowManager.destroy();
  }
}

class _Listener extends WindowListener {
  static final _Listener instance = _Listener();

  @override
  void onWindowClose() async {
    if (!WindowCloseGuard._active) return;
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
    }
    // Without a dialog (should not happen) — stay safe: do nothing.
  }
}
