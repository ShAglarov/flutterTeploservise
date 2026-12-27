import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler {
  private var pushEvents: FlutterEventSink?
  private var pushSubscription = 0
  private var notificationsAllowed = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let tokens = FlutterEventChannel(
      name: "pulse/apns", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    tokens.setStreamHandler(self)
    let updates = FlutterMethodChannel(
      name: "pulse/ios_updates",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    updates.setMethodCallHandler { call, result in
      guard call.method == "installedBuild" else {
        result(FlutterMethodNotImplemented)
        return
      }
      // Only test IPAs prepared by Pulse Deploy have a channel and signing deadline.
      guard let info = Bundle.main.infoDictionary,
            let channel = info["PulseUpdateChannel"] as? String,
            let expires = info["PulseSigningExpiry"] as? Int,
            let version = info["CFBundleShortVersionString"] as? String,
            let build = info["CFBundleVersion"] as? String,
            let bundle = Bundle.main.bundleIdentifier else {
        result(nil)
        return
      }
      result(["channel": channel, "bundle": bundle, "version": version,
              "build": build, "expires": expires] as [String: Any])
    }
  }

  // Only an authenticated Flutter session subscribes. An OS permission
  // dialog can outlive that session, so discard callbacks from older listens.
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    pushSubscription += 1
    let subscription = pushSubscription
    pushEvents = events
    notificationsAllowed = false
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
      [weak self] granted, error in
      DispatchQueue.main.async {
        guard let self, self.pushSubscription == subscription else { return }
        if error != nil {
          self.pushEvents?(FlutterError(code: "apns_permission", message: nil, details: nil))
          return
        }
        guard granted else { return }
        self.notificationsAllowed = true
        UIApplication.shared.registerForRemoteNotifications()
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    pushSubscription += 1
    notificationsAllowed = false
    pushEvents = nil
    return nil
  }

  override func application(_ application: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    guard notificationsAllowed, let topic = Bundle.main.bundleIdentifier, !deviceToken.isEmpty else { return }
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    pushEvents?(["token": token, "topic": topic])
  }

  override func application(_ application: UIApplication,
                            didFailToRegisterForRemoteNotificationsWithError error: Error) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    guard notificationsAllowed else { return }
    pushEvents?(FlutterError(code: "apns_registration", message: nil, details: nil))
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list, .sound, .badge])
  }
}
