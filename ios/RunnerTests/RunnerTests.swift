import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {
  func testTokenBeforeFlutterOrPermission() {
    var push = PushRegistration()
    push.receive(Data([0, 10, 255]))
    XCTAssertNil(push.authorizedToken)
    push.reset()
    XCTAssertNil(push.authorizedToken)
    push.authorize(push.generation)
    XCTAssertEqual(push.authorizedToken, "000aff")
  }

  func testLatePermissionAfterLogoutCannotAuthorizeNewSession() {
    var push = PushRegistration()
    push.reset()
    let old = push.generation
    push.reset()
    push.receive(Data([42]))
    push.authorize(old)
    XCTAssertNil(push.authorizedToken)
    push.authorize(push.generation)
    XCTAssertEqual(push.authorizedToken, "2a")
    push.reset()
    XCTAssertNil(push.authorizedToken)
  }

  func testPermissionBeforeTokenAndRotation() {
    var push = PushRegistration()
    push.reset()
    push.authorize(push.generation)
    push.receive(Data())
    XCTAssertNil(push.authorizedToken)
    push.receive(Data([1, 2]))
    XCTAssertEqual(push.authorizedToken, "0102")
    push.receive(Data([171, 205]))
    XCTAssertEqual(push.authorizedToken, "abcd")
    push.clear()
    push.authorize(push.generation)
    XCTAssertNil(push.authorizedToken)
  }

  func testConfirmedPaymentNeedsSingleRecipientAndMatchingTicket() {
    let audience = PushAudience(user: 3, organization: 10)
    let ticket = String(repeating: "a", count: 32)
    var data: [String: Any] = [
      "type": "finance_payment_confirmed", "organization_id": 10, "recipient_ids": [3],
      "ticket": ticket, "event_id": "payment-" + ticket,
    ]
    XCTAssertTrue(audience.accepts(data))
    data["organization_id"] = 11
    XCTAssertFalse(audience.accepts(data))
    data["organization_id"] = 10
    data["recipient_ids"] = [3, 4]
    XCTAssertFalse(audience.accepts(data))
    data["recipient_ids"] = [3]
    data["ticket"] = "wrong"
    XCTAssertFalse(audience.accepts(data))
  }

  func testIncidentAlertsOnlyForCurrentAccount() {
    let audience = PushAudience(user: 3, organization: 10)
    var data: [String: Any] = ["incident_id": 25, "organization_id": 10, "action_user_id": 4]
    XCTAssertFalse(audience.accepts(data))
    data["recipient_ids"] = [3]
    XCTAssertTrue(audience.accepts(data))
    data["action_user_id"] = 3
    XCTAssertFalse(audience.accepts(data))
    data["action_user_id"] = 4
    data["recipient_ids"] = [2]
    XCTAssertFalse(audience.accepts(data))
    data["recipient_ids"] = [3]
    data["organization_id"] = 11
    XCTAssertFalse(audience.accepts(data))
  }

  func testForegroundIncidentOnlyForCurrentLogin() throws {
    let audience = PushAudience(user: 3, organization: 10, generation: 7)
    let payload = Data("""
      {"aps":{"alert":{"body":"test"}},"organization_id":10,"recipient_ids":[3,4],
       "incident_id":25,"action_user_id":4,"event_id":"incident-event-8","type":"incident_resolved"}
      """.utf8)
    var data = try XCTUnwrap(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
    let received = audience.foreground(data, receivedGeneration: 7, messageID: "apns-1")
    XCTAssertTrue(received.show)
    let hint = try XCTUnwrap(received.incident)
    XCTAssertEqual(hint["generation"] as? Int, 7)
    XCTAssertEqual(hint["organization_id"] as? Int, 10)
    XCTAssertEqual(hint["user"] as? Int, 3)
    XCTAssertEqual(hint["incident_id"] as? Int, 25)
    XCTAssertEqual(hint["type"] as? String, "incident_resolved")
    XCTAssertEqual(hint["event_id"] as? String, "incident-event-8")
    XCTAssertEqual(hint["message_id"] as? String, "apns-1")
    XCTAssertEqual(hint.count, 7)
    let stale = audience.foreground(data, receivedGeneration: 6, messageID: "apns-2")
    XCTAssertFalse(stale.show)
    XCTAssertNil(stale.incident)
    data["type"] = "new_comment"
    let comment = audience.foreground(data, receivedGeneration: 7, messageID: "apns-3")
    XCTAssertTrue(comment.show)
    XCTAssertNil(comment.incident)
    data["type"] = "incident_created"
    data["recipient_ids"] = [4]
    let other = audience.foreground(data, receivedGeneration: 7, messageID: "apns-4")
    XCTAssertFalse(other.show)
    XCTAssertNil(other.incident)
  }

  func testNotificationTapBeforeFlutterIsConsumedOnceAndClearedOnLogout() {
    let events = NotificationOpens()
    let now = Date()
    var count = 0
    events.receive(id: "first", date: now, data: ["incident_id": 10])
    _ = events.onListen(withArguments: nil) { _ in count += 1 }
    XCTAssertEqual(count, 1)
    events.receive(id: "first", date: now, data: ["incident_id": 10])
    XCTAssertEqual(count, 1)
    events.receive(id: "second", date: now, data: ["incident_id": 12])
    XCTAssertEqual(count, 2)
    _ = events.onCancel(withArguments: nil)
    events.receive(id: "third", date: now, data: ["incident_id": 14])
    events.clear()
    _ = events.onListen(withArguments: nil) { _ in count += 1 }
    XCTAssertEqual(count, 2)
  }

}

import CoreLocation

final class WorkLocationTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let shiftID = UUID().uuidString
  private let requestID = UUID().uuidString
  private let secret = String(repeating: "bc", count: 32)

  private var configuration: [String: Any] {
    ["user": 7, "organization": 12, "device_id": "phone", "api_base_url": "https://pulse.example/api/v1",
     "share_id": shiftID, "secret": secret, "expires_at": 1_800_000_060]
  }

  private var payload: [String: Any] {
    ["type": "action", "action": "ping_location", "organization_id": 12, "recipient_ids": [7],
     "target_device_id": "phone", "share_id": shiftID, "request_id": requestID, "expires_at": 1_800_000_040]
  }

  func testGrantMustBeExplicitUnexpiredAndOverHTTPS() throws {
    let share = try XCTUnwrap(WorkLocationShare(configuration, at: now))
    XCTAssertNil(share.summary["secret"])
    XCTAssertNil(WorkLocationShare(share.summary, at: now))
    XCTAssertNil(WorkLocationShare(configuration, at: now.addingTimeInterval(60)))
    for base in ["http://pulse.example/api/v1", "https://user@pulse.example/api/v1",
                 "https://pulse.example/api/v1?q=1", "https://pulse.example/unrelated"] {
      var data = configuration
      data["api_base_url"] = base
      XCTAssertNil(WorkLocationShare(data, at: now))
    }
    var data = configuration
    data["secret"] = String(repeating: "s", count: 64)
    XCTAssertNil(WorkLocationShare(data, at: now))
  }

  func testInvitationMustMatchEmployeeOrganizationDeviceAndCurrentShift() throws {
    let share = try XCTUnwrap(WorkLocationShare(configuration, at: now))
    let badValues: [String: Any] = [
      "action": "unrelated", "recipient_ids": [8, 7], "organization_id": 13,
      "target_device_id": "tablet", "share_id": UUID().uuidString,
      "request_id": "invalid", "expires_at": 1_800_000_000,
    ]
    for (field, value) in badValues {
      var data = payload
      data[field] = value
      XCTAssertNil(WorkLocationPing(data, share: share, at: now), field)
      data.removeValue(forKey: field)
      XCTAssertNil(WorkLocationPing(data, share: share, at: now), field)
    }
    XCTAssertNil(WorkLocationPing(["action": "ping_location"], share: share, at: now))
    var data = payload
    data["api_base_url"] = "https://other.example/api/v1"
    data["secret"] = String(repeating: "d", count: 64)
    let ping = try XCTUnwrap(WorkLocationPing(data, share: share, at: now))
    XCTAssertEqual(ping.share.api.host, "pulse.example")
    XCTAssertEqual(ping.credentials["secret"] as? String, secret)
    XCTAssertNil(ping.credentials["latitude"])
    XCTAssertNil(ping.credentials["longitude"])
  }

  func testWhileInUseCannotCollectFromBackground() {
    XCTAssertFalse(WorkLocationPing.allowed(.denied, foreground: true))
    XCTAssertFalse(WorkLocationPing.allowed(.restricted, foreground: true))
    XCTAssertFalse(WorkLocationPing.allowed(.notDetermined, foreground: true))
    XCTAssertFalse(WorkLocationPing.allowed(.authorizedWhenInUse, foreground: false))
    XCTAssertTrue(WorkLocationPing.allowed(.authorizedWhenInUse, foreground: true))
    XCTAssertTrue(WorkLocationPing.allowed(.authorizedAlways, foreground: false))
  }

  func testOnlyFreshFixAfterRequestAndBeforeDeadlinesCanBeSent() throws {
    let share = try XCTUnwrap(WorkLocationShare(configuration, at: now))
    let ping = try XCTUnwrap(WorkLocationPing(payload, share: share, at: now))
    func fix(_ delta: Double, latitude: Double = 51.1, accuracy: Double = 12.5) -> CLLocation {
      CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: 2.2),
                 altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1,
                 timestamp: now.addingTimeInterval(delta))
    }
    let time = now.addingTimeInterval(5)
    XCTAssertNil(ping.response(for: fix(-1), at: time))
    XCTAssertNil(ping.response(for: fix(6), at: time))
    XCTAssertNil(ping.response(for: fix(1, latitude: 102), at: time))
    XCTAssertNil(ping.response(for: fix(1, accuracy: -1), at: time))
    XCTAssertNil(ping.response(for: fix(1), at: now.addingTimeInterval(17)))
    XCTAssertNil(ping.response(for: fix(39), at: now.addingTimeInterval(40)))
    let body = try XCTUnwrap(ping.response(for: fix(4), at: time))
    XCTAssertEqual(body["timestamp"] as? Int, 1_800_000_004)
    XCTAssertEqual(body["request_id"] as? String, requestID)
    XCTAssertEqual(body["latitude"] as? Double, 51.1)
    XCTAssertEqual(body["accuracy"] as? Double, 12.5)
    var late = payload
    late["expires_at"] = 1_800_000_120
    let latePing = try XCTUnwrap(WorkLocationPing(late, share: share, at: now))
    XCTAssertNil(latePing.response(for: fix(59), at: now.addingTimeInterval(60)))
  }
}

private final class FakeWorkLocationManager: CLLocationManager {
  var fixes = 0
  var onFix: (() -> Void)?
  override var authorizationStatus: CLAuthorizationStatus { .authorizedAlways }
  override var allowsBackgroundLocationUpdates: Bool { get { true } set {} }
  override var showsBackgroundLocationIndicator: Bool { get { true } set {} }
  override func requestLocation() {
    fixes += 1
    onFix?()
    let fix = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 51, longitude: 2), altitude: 0,
                         horizontalAccuracy: 7, verticalAccuracy: -1, timestamp: Date())
    delegate?.locationManager?(self, didUpdateLocations: [fix])
  }
  override func stopUpdatingLocation() {}
}

/// Every HTTP request in these tests terminates in memory.
private final class WorkLocationProtocol: URLProtocol {
  static var active = true
  static var requests: [String] = []
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}
  override func startLoading() {
    let url = request.url!
    Self.requests.append(url.path)
    let check = Self.active ? "{\"active\":true}" : "{\"active\":false}"
    let body = url.lastPathComponent == "check" ? check : "{\"status\":\"received\"}"
    let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                   headerFields: ["Content-Type": "application/json"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}

extension WorkLocationTests {
  func testPreflightDeduplicatesSilentPushAndSocketAndStopsOnRevocation() throws {
    for scenario in ["approved", "denied", "revoked"] {
      let now = Date()
      var local = configuration
      local["expires_at"] = Int(now.timeIntervalSince1970) + 3600
      var share = WorkLocationShare(local, at: now)
      var request = payload
      request["expires_at"] = Int(now.timeIntervalSince1970) + 60
      let config = URLSessionConfiguration.ephemeral
      config.protocolClasses = [WorkLocationProtocol.self]
      WorkLocationProtocol.requests = []
      WorkLocationProtocol.active = scenario != "denied"
      let manager = FakeWorkLocationManager()
      if scenario == "revoked" { manager.onFix = { share = nil } }
      let handler = WorkLocation(currentShare: { share }, newManager: { manager }, config: config)
      let done = expectation(description: scenario)
      done.expectedFulfillmentCount = 2
      let reply: (UIBackgroundFetchResult) -> Void = { state in
        XCTAssertEqual(state, scenario == "approved" ? .newData : .noData)
        done.fulfill()
      }
      XCTAssertTrue(handler.receive(request, completion: reply))
      XCTAssertTrue(handler.receive(request, completion: reply))
      wait(for: [done], timeout: 5)
      XCTAssertEqual(manager.fixes, scenario == "denied" ? 0 : 1)
      let routes = ["/api/v1/users/work-location/check"]
      XCTAssertEqual(WorkLocationProtocol.requests, scenario == "approved"
                     ? routes + ["/api/v1/users/work-location/respond"] : routes)
      XCTAssertFalse(handler.receive(request))
    }
  }
}
