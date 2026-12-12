import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var powerChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Low Power Mode must be reflected while the app is in the foreground, not
    // only after a relaunch, so the state change is forwarded to Dart.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(powerStateDidChange),
      name: .NSProcessInfoPowerStateDidChange,
      object: nil
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PowerChannel") {
      let channel = FlutterMethodChannel(
        name: "app.system/power",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "isPowerSaveMode":
          // iOS calls this Low Power Mode; it also lowers the frame rate.
          result(ProcessInfo.processInfo.isLowPowerModeEnabled)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      powerChannel = channel
    }
  }

  @objc private func powerStateDidChange() {
    powerChannel?.invokeMethod(
      "powerStateChanged",
      arguments: ProcessInfo.processInfo.isLowPowerModeEnabled
    )
  }
}
