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
