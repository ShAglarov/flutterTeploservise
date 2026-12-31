import Flutter
import UIKit
import UserNotifications

// APNs can call the delegate before Flutter subscribes or while iOS is
// asking for permission. Keep the token in memory only, scoped to this run.
struct PushRegistration {
  private var token: Data?
  private(set) var generation = 0
  private(set) var allowed = false

  mutating func reset() {
    generation += 1
    allowed = false
  }

  mutating func clear() {
    reset()
    token = nil
  }

  mutating func authorize(_ subscription: Int) {
    guard subscription == generation else { return }
    allowed = true
  }

  mutating func receive(_ data: Data) {
    if !data.isEmpty { token = data }
  }

  var authorizedToken: String? {
    guard allowed, let token else { return nil }
    return token.map { String(format: "%02x", $0) }.joined()
  }
}

struct PushAudience {
  let user: Int
  let organization: Int?
  var generation: Int? = nil

  func accepts(_ data: [AnyHashable: Any]) -> Bool {
    if let org = data["organization_id"], org as? Int != organization { return false }
    let advance = data["type"] as? String == "advance_tasks"
    if advance || data["type"] as? String == "finance_payment_confirmed" {
      guard let organization, organization > 0,
            data["organization_id"] as? Int == organization,
            data["recipient_ids"] as? [Int] == [user],
            let ticket = data["ticket"] as? String, ticket.utf8.count == 32,
            ticket.allSatisfy({ "0123456789abcdef".contains($0) }),
            data["event_id"] as? String == (advance ? "advance-" : "payment-") + ticket else { return false }
      return true
    }
    if data["action_user_id"] as? Int == user { return false }
    if data["incident_id"] != nil {
      guard organization != nil, data["organization_id"] != nil,
            let recipients = data["recipient_ids"] as? [Int] else { return false }
      return recipients.contains(user)
    }
    return (data["recipient_ids"] as? [Int])?.contains(user) ?? true
  }

  func foreground(_ data: [AnyHashable: Any], receivedGeneration: Int?, messageID: String)
    -> (show: Bool, incident: [String: Any]?) {
    guard generation == receivedGeneration, accepts(data) else { return (false, nil) }
    // A live hint carries no alert text or list of other recipients. It
    // cannot cause a navigation, even if Flutter is not listening yet.
    guard let generation, let organization,
          let id = data["incident_id"] as? Int, id > 0,
          let type = data["type"] as? String,
          ["incident_created", "incident_updated", "incident_resolved"].contains(type)
      else { return (true, nil) }
    return (true, [
      "generation": generation, "user": user, "organization_id": organization,
      "incident_id": id, "type": type, "event_id": data["event_id"] as? String ?? "",
      "message_id": messageID,
    ])
  }
}

// On cold launch the scene can receive the tap before the Flutter engine starts.
// Only the latest tap is relevant. iOS can report it via both delegates.
final class NotificationOpens: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var pending: [AnyHashable: Any]?
  private var last: (String, Date)?

  func receive(id: String, date: Date, data: [AnyHashable: Any]) {
    if let last, last == (id, date) { return }
    last = (id, date)
    if let sink {
      sink(data)
    } else {
      pending = data
    }
  }

  func clear() {
    pending = nil
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    if let pending { events(pending) }
    pending = nil
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler {
  private var pushEvents: FlutterEventSink?
  private var registration = PushRegistration()
  private let audienceLock = NSLock()
  private var activeAudience: PushAudience?
  private var audience: PushAudience? {
    get {
      audienceLock.lock()
      defer { audienceLock.unlock() }
      return activeAudience
    }
    set {
      audienceLock.lock()
      defer { audienceLock.unlock() }
      activeAudience = newValue
    }
  }
  private var notifications: FlutterMethodChannel?
  private let opens = NotificationOpens()
  let workLocation = WorkLocation()

  func clearBadge() {
    if #available(iOS 16.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(0, withCompletionHandler: nil)
    } else {
      UIApplication.shared.applicationIconBadgeNumber = 0
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    clearBadge()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let location = FlutterMethodChannel(
      name: "pulse/work_location", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    location.setMethodCallHandler(workLocation.handle)
    let tokens = FlutterEventChannel(
      name: "pulse/apns", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    tokens.setStreamHandler(self)
    let taps = FlutterEventChannel(
      name: "pulse/notification_opens", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    taps.setStreamHandler(opens)
    let notifications = FlutterMethodChannel(
      name: "pulse/notifications", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    self.notifications = notifications
    notifications.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "session":
        if let args = call.arguments as? [String: Any], let user = args["user"] as? Int {
          self?.audience = PushAudience(user: user, organization: args["organization"] as? Int,
                                        generation: args["generation"] as? Int)
        } else {
          self?.audience = nil
        }
      case "clear":
        self?.audience = nil
        self?.registration.clear()
        self?.opens.clear()
        self?.clearBadge()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UIApplication.shared.unregisterForRemoteNotifications()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
    let settings = FlutterMethodChannel(
      name: "pulse/apns_settings", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    settings.setMethodCallHandler { call, result in
      switch call.method {
      case "permission":
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          let status: String
          switch settings.authorizationStatus {
          case .notDetermined: status = "notDetermined"
          case .denied: status = "denied"
          case .authorized: status = "authorized"
          case .provisional, .ephemeral: status = "provisional"
          @unknown default: status = "unknown"
          }
          DispatchQueue.main.async { result(status) }
        }
      case "openSettings":
        let address: String
        if #available(iOS 16.0, *) {
          address = UIApplication.openNotificationSettingsURLString
        } else {
          address = UIApplication.openSettingsURLString
        }
        guard let url = URL(string: address) else { result(false); return }
        UIApplication.shared.open(url) { result($0) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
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
    registration.reset()
    let subscription = registration.generation
    pushEvents = events
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
      [weak self] granted, error in
      DispatchQueue.main.async {
        guard let self, self.registration.generation == subscription else { return }
        if error != nil {
          self.pushEvents?(FlutterError(code: "apns_permission", message: nil, details: nil))
          return
        }
        guard granted else {
          self.pushEvents?(FlutterError(code: "apns_denied", message: nil, details: nil))
          return
        }
        self.registration.authorize(subscription)
        self.publishToken()
        // Ask again even after replay, so a rotated token is forwarded.
        UIApplication.shared.registerForRemoteNotifications()
        for delay in [8, 18] {
          DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay)) { [weak self] in
            guard let self, self.registration.generation == subscription,
                  self.registration.authorizedToken == nil else { return }
            UIApplication.shared.registerForRemoteNotifications()
          }
        }
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    registration.reset()
    pushEvents = nil
    return nil
  }

  override func application(_ application: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    registration.receive(deviceToken)
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    publishToken()
  }

  override func application(_ application: UIApplication,
                            didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                            fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
    guard userInfo["action"] as? String == "ping_location" else {
      super.application(application, didReceiveRemoteNotification: userInfo, fetchCompletionHandler: completionHandler)
      return
    }
    workLocation.receive(userInfo, completion: completionHandler)
  }

  private func publishToken() {
    guard let token = registration.authorizedToken, let topic = Bundle.main.bundleIdentifier else { return }
    pushEvents?(["token": token, "topic": topic])
  }

  override func application(_ application: UIApplication,
                            didFailToRegisterForRemoteNotificationsWithError error: Error) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    guard registration.allowed, registration.authorizedToken == nil else { return }
    pushEvents?(FlutterError(code: "apns_registration", message: nil, details: nil))
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    // The delegate may run off the main queue. A new login can occur before
    // the Flutter channel is called, even for the same user and organization.
    let receivedGeneration = audience?.generation
    DispatchQueue.main.async {
      let request = notification.request
      let action = self.audience?.foreground(
        request.content.userInfo, receivedGeneration: receivedGeneration,
        messageID: "\(request.identifier):\(notification.date.timeIntervalSince1970)"
      )
      guard let action, action.show else {
        completionHandler([])
        return
      }
      completionHandler([.banner, .list, .sound])

      if let incident = action.incident {
        self.notifications?.invokeMethod("foregroundIncident", arguments: incident)
      }
    }
  }

  func openNotification(_ response: UNNotificationResponse) {
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
    let request = response.notification.request
    opens.receive(id: request.identifier, date: response.notification.date, data: request.content.userInfo)
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                       didReceive response: UNNotificationResponse,
                                       withCompletionHandler completionHandler: @escaping () -> Void) {
    DispatchQueue.main.async {
      self.openNotification(response)
      completionHandler()
    }
  }
}
