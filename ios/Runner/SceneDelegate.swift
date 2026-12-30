import CoreSpotlight
import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private let advanceSearch = AdvanceSearch()

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    let delegate = UIApplication.shared.delegate as? AppDelegate
    delegate?.clearBadge()
    delegate?.workLocation.resolvePermission()
  }

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      advanceSearch.attach(controller.binaryMessenger)
    }
    for activity in connectionOptions.userActivities where advanceSearch.receive(activity) {
      break
    }
    if let response = connectionOptions.notificationResponse {
      (UIApplication.shared.delegate as? AppDelegate)?.openNotification(response)
    }
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    if !advanceSearch.receive(userActivity) {
      super.scene(scene, continue: userActivity)
    }
  }
}

/// Private, expiring shortcuts. Spotlight has no access to the finance API.
/// The Flutter navigator accepts only identifiers in its current menu.
private final class AdvanceSearch {
  private let domain = "pulse.advance.menu"
  private let index = CSSearchableIndex(name: "pulse.advance.menu", protectionClass: .complete)
  private var channel: FlutterMethodChannel?
  private var pending: String?
  private var revision = 0

  func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "pulse/advance_search", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "replace":
        self.replace(call.arguments as? [[String: Any]] ?? [])
        result(nil)
      case "take":
        let target = self.pending
        self.pending = nil
        result(target)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func receive(_ activity: NSUserActivity) -> Bool {
    guard activity.activityType == CSSearchableItemActionType,
          let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
          id.hasPrefix(domain + ".advance_") else { return false }
    pending = String(id.dropFirst(domain.count + 1))
    channel?.invokeMethod("open", arguments: nil)
    return true
  }

  private func replace(_ entries: [[String: Any]]) {
    revision += 1
    let current = revision
    let items = entries.compactMap { row -> CSSearchableItem? in
      guard let key = row["key"] as? String, key.hasPrefix("advance_"),
            let title = row["title"] as? String else { return nil }
      let attributes = CSSearchableItemAttributeSet(itemContentType: "public.content")
      attributes.title = title
      attributes.keywords = row["keywords"] as? [String]
      let item = CSSearchableItem(uniqueIdentifier: domain + "." + key,
                                  domainIdentifier: domain, attributeSet: attributes)
      item.expirationDate = Date().addingTimeInterval(24 * 60 * 60)
      return item
    }
    index.deleteSearchableItems(withDomainIdentifiers: [domain]) { [weak self] _ in
      DispatchQueue.main.async {
        guard let self, self.revision == current, !items.isEmpty else { return }
        self.index.indexSearchableItems(items)
      }
    }
  }
}
