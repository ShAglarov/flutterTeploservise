import CoreLocation
import Flutter
import Security
import UIKit

/// A temporary grant for this installation only. Neither endpoint nor secret
/// ever come from a push. Coordinates are never written to local storage.
struct WorkLocationShare: Equatable {
  let user: Int
  let organization: Int
  let device: String
  let api: URL
  let expires: Int
  let id: String
  let secret: String

  init?(_ data: [String: Any], at now: Date) {
    guard let user = data["user"] as? Int, user > 0,
          let org = data["organization"] as? Int, org > 0,
          let device = data["device_id"] as? String, !device.isEmpty,
          let base = data["api_base_url"] as? String, let api = URL(string: base),
          api.scheme?.lowercased() == "https", !(api.host ?? "").isEmpty,
          api.user == nil, api.password == nil, api.query == nil, api.fragment == nil,
          api.path.hasSuffix("/api/v1"),
          let expires = data["expires_at"] as? Int, Double(expires) > now.timeIntervalSince1970,
          let id = data["share_id"] as? String, UUID(uuidString: id) != nil,
          let secret = data["secret"] as? String, secret.utf8.count == 64,
          secret.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
    self.user = user
    organization = org
    self.device = device
    self.api = api
    self.expires = expires
    self.id = id
    self.secret = secret
  }

  var summary: [String: Any] {
    ["user": user, "organization": organization, "device_id": device, "api_base_url": api.absoluteString,
     "expires_at": expires, "share_id": id]
  }
}

struct WorkLocationPing {
  let share: WorkLocationShare
  let id: String
  let received: Date
  let deadline: Date

  init?(_ data: [AnyHashable: Any], share: WorkLocationShare, at now: Date) {
    guard data["action"] as? String == "ping_location",
          data["organization_id"] as? Int == share.organization,
          data["recipient_ids"] as? [Int] == [share.user],
          data["target_device_id"] as? String == share.device,
          data["share_id"] as? String == share.id,
          let id = data["request_id"] as? String, UUID(uuidString: id) != nil,
          let expires = data["expires_at"] as? Int else { return nil }
    deadline = Date(timeIntervalSince1970: Double(min(expires, share.expires)))
    guard deadline > now else { return nil }
    self.share = share
    self.id = id
    received = now
  }

  var credentials: [String: Any] {
    ["share_id": share.id, "device_id": share.device, "request_id": id, "secret": share.secret]
  }

  func response(for fix: CLLocation, at now: Date) -> [String: Any]? {
    if #available(iOS 15.0, *), fix.sourceInformation?.isSimulatedBySoftware == true { return nil }
    guard now < deadline, fix.timestamp >= received, fix.timestamp <= now,
          now.timeIntervalSince(fix.timestamp) <= 15,
          fix.horizontalAccuracy.isFinite, fix.horizontalAccuracy >= 0,
          CLLocationCoordinate2DIsValid(fix.coordinate),
          fix.coordinate.latitude != 0 || fix.coordinate.longitude != 0 else { return nil }
    var data = credentials
    data["latitude"] = fix.coordinate.latitude
    data["longitude"] = fix.coordinate.longitude
    data["accuracy"] = fix.horizontalAccuracy
    data["timestamp"] = Int(fix.timestamp.timeIntervalSince1970)
    return data
  }

  static func allowed(_ status: CLAuthorizationStatus, foreground: Bool) -> Bool {
    status == .authorizedAlways || (foreground && status == .authorizedWhenInUse)
  }
}

private enum WorkLocationStorage {
  // A fresh install must not revive a Keychain item left by the old install.
  private static let marker = "pulse.workLocation.current"
  private static let key: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "pulse") + ".work-location",
    kSecAttrAccount as String: "shift",
  ]

  static func clear() {
    UserDefaults.standard.removeObject(forKey: marker)
    SecItemDelete(key as CFDictionary)
  }

  static func save(_ share: WorkLocationShare) -> Bool {
    clear()
    var values = share.summary
    values["secret"] = share.secret
    guard let bytes = try? JSONSerialization.data(withJSONObject: values) else { return false }
    var item = key
    item[kSecValueData as String] = bytes
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
    UserDefaults.standard.set(share.id, forKey: marker)
    return true
  }

  static func current() -> WorkLocationShare? {
    guard let expected = UserDefaults.standard.string(forKey: marker) else { return nil }
    var query = key
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess else { return nil }
    guard let bytes = value as? Data,
          let data = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
          let share = WorkLocationShare(data, at: Date()), expected == share.id else {
      clear()
      return nil
    }
    return share
  }
}

private final class NoLocationRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  completionHandler: @escaping (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}

/// One request, one Core Location fix, no periodic background tracking.
/// The APNs completion waits for the server, even if Flutter hasn't launched.
final class WorkLocation: NSObject, CLLocationManagerDelegate {
  private var permissionManager: CLLocationManager?
  private var permissionResult: FlutterResult?
  private var active: WorkLocationPing?
  private var manager: CLLocationManager?
  private var network: URLSessionDataTask?
  private var timer: DispatchWorkItem?
  private var completions: [(UIBackgroundFetchResult) -> Void] = []
  private var seen: [String: Date] = [:]
  private let currentShare: () -> WorkLocationShare?
  private let newManager: () -> CLLocationManager
  private let session: URLSession

  init(currentShare: @escaping () -> WorkLocationShare? = WorkLocationStorage.current,
       newManager: @escaping () -> CLLocationManager = { CLLocationManager() },
       config: URLSessionConfiguration = .ephemeral) {
    self.currentShare = currentShare
    self.newManager = newManager
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForRequest = 6
    config.timeoutIntervalForResource = 7
    session = URLSession(configuration: config, delegate: NoLocationRedirects(), delegateQueue: nil)
    super.init()
  }

  deinit {
    session.invalidateAndCancel()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let data = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "permission":
      DispatchQueue.global(qos: .userInitiated).async {
        let enabled = CLLocationManager.locationServicesEnabled()
        DispatchQueue.main.async {
          result(enabled ? Self.permissionName(CLLocationManager().authorizationStatus) : "disabled")
        }
      }
    case "requestPermission":
      requestPermission(result)
    case "configure":
      guard let share = WorkLocationShare(data, at: Date()),
            WorkLocationPing.allowed(CLLocationManager().authorizationStatus, foreground: true) else {
        result(false)
        return
      }
      finish(.noData)
      result(WorkLocationStorage.save(share))
    case "clear":
      WorkLocationStorage.clear()
      finish(.noData)
      result(nil)
    case "current":
      result(currentShare()?.summary)
    case "handle":
      result(receive(data))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // This is the only permission prompt, invoked by the employee's button.
  private func requestPermission(_ result: @escaping FlutterResult) {
    guard permissionResult == nil, UIApplication.shared.applicationState == .active else {
      result("denied")
      return
    }
    permissionResult = result
    DispatchQueue.global(qos: .userInitiated).async {
      let enabled = CLLocationManager.locationServicesEnabled()
      DispatchQueue.main.async {
        guard enabled, UIApplication.shared.applicationState == .active else {
          self.finishPermission("disabled")
          return
        }
        let manager = CLLocationManager()
        self.permissionManager = manager
        switch manager.authorizationStatus {
        case .authorizedAlways:
          self.finishPermission("always")
        case .notDetermined, .authorizedWhenInUse:
          manager.delegate = self
          manager.requestAlwaysAuthorization()
          // iOS may decline a repeat upgrade without a delegate callback.
          DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak manager] in
            guard let self, let manager, self.permissionManager === manager,
                  UIApplication.shared.applicationState == .active else { return }
            self.resolvePermission()
          }
        default:
          self.finishPermission("denied")
        }
      }
    }
  }

  private static func permissionName(_ status: CLAuthorizationStatus) -> String {
    switch status {
    case .authorizedAlways: return "always"
    case .authorizedWhenInUse: return "whileInUse"
    default: return "denied"
    }
  }

  func resolvePermission() {
    guard let manager = permissionManager, manager.authorizationStatus != .notDetermined else { return }
    finishPermission(Self.permissionName(manager.authorizationStatus))
  }

  private func finishPermission(_ status: String) {
    let result = permissionResult
    permissionResult = nil
    permissionManager?.delegate = nil
    permissionManager = nil
    result?(status)
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager === permissionManager {
      // The initial When In Use callback can precede the upgrade prompt.
      if manager.authorizationStatus != .authorizedWhenInUse { resolvePermission() }
    } else if manager === self.manager && !allowed(manager) {
      finish(.noData)
    }
  }

  private func allowed(_ manager: CLLocationManager) -> Bool {
    WorkLocationPing.allowed(manager.authorizationStatus, foreground: UIApplication.shared.applicationState == .active)
  }

  @discardableResult
  func receive(_ data: [AnyHashable: Any], completion: ((UIBackgroundFetchResult) -> Void)? = nil) -> Bool {
    let now = Date()
    guard let share = currentShare(),
          let ping = WorkLocationPing(data, share: share, at: now) else {
      completion?(.noData)
      return false
    }
    if active?.id == ping.id {
      if let completion { completions.append(completion) }
      return true
    }
    seen = seen.filter { $0.value > now }
    let manager = newManager()
    guard active == nil, seen[ping.id] == nil, allowed(manager) else {
      completion?(.noData)
      return false
    }
    self.manager = manager
    active = ping
    seen[ping.id] = ping.deadline
    if let completion { completions.append(completion) }
    let timeout = DispatchWorkItem { [weak self] in self?.finish(.failed) }
    timer = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + min(24, ping.deadline.timeIntervalSinceNow), execute: timeout)

    // Check remote consent and shift validity before accessing GPS.
    post(ping, path: "check", body: ping.credentials) { [weak self] result in
      guard let self else { return }
      guard result?["active"] as? Bool == true, self.valid(ping) else {
        self.finish(.noData)
        return
      }
      manager.delegate = self
      manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
      manager.showsBackgroundLocationIndicator = true
      manager.allowsBackgroundLocationUpdates = true
      manager.requestLocation()
    }
    return true
  }

  private func valid(_ ping: WorkLocationPing) -> Bool {
    guard let manager, active?.id == ping.id, Date() < ping.deadline, allowed(manager) else { return false }
    return currentShare() == ping.share
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard manager === self.manager, let ping = active else { return }
    manager.delegate = nil
    manager.stopUpdatingLocation()
    guard valid(ping), let fix = locations.last, let data = ping.response(for: fix, at: Date()) else {
      finish(.noData)
      return
    }
    post(ping, path: "respond", body: data) { [weak self] result in
      self?.finish(result?["status"] as? String == "received" ? .newData : .failed)
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    if manager === self.manager { finish(.failed) }
  }

  private func post(_ ping: WorkLocationPing, path: String, body: [String: Any],
                    completion: @escaping ([String: Any]?) -> Void) {
    let url = ping.share.api.appendingPathComponent("users/work-location/" + path)
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    guard let bytes = try? JSONSerialization.data(withJSONObject: body) else {
      finish(.failed)
      return
    }
    request.httpBody = bytes
    let task = session.dataTask(with: request) { [weak self] data, response, error in
      DispatchQueue.main.async {
        guard let self, self.active?.id == ping.id else { return }
        guard error == nil, let http = response as? HTTPURLResponse, http.statusCode == 200,
              let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
          completion(nil)
          return
        }
        completion(json)
      }
    }
    network = task
    task.resume()
  }

  private func finish(_ result: UIBackgroundFetchResult) {
    timer?.cancel()
    timer = nil
    network?.cancel()
    network = nil
    manager?.delegate = nil
    manager?.stopUpdatingLocation()
    manager = nil
    active = nil
    let callbacks = completions
    completions.removeAll()
    callbacks.forEach { $0(result) }
  }
}
