import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(_ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    completionWatch.register()
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = self
    return launched
  }

  private let completionWatch = CompletionWatch()
  private var terminalKeyboard: TerminalKeyboard?
  /// The simulator suite reads this to hand the open picker a test photo.
  @objc private(set) var photoPicker: PhotoPicker?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RelayTerminalControls") else {
      return
    }
    FlutterEventChannel(name: "relay/networkChanges", binaryMessenger: registrar.messenger())
      .setStreamHandler(TerminalNetworkChanges())
    FlutterEventChannel(name: "relay/sshHosts", binaryMessenger: registrar.messenger())
      .setStreamHandler(SSHBrowser())
    completionWatch.bind(registrar.messenger())
    _ = ConnectionVault(messenger: registrar.messenger())
    _ = SSHKeyPicker(registrar: registrar)
    photoPicker = PhotoPicker(registrar: registrar)
    terminalKeyboard = TerminalKeyboard(messenger: registrar.messenger())
    registrar.register(TerminalPasteFactory(registrar.messenger()), withId: "relay/terminalPaste")
  }
}
