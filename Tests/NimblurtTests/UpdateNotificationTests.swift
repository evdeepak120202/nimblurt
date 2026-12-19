import XCTest

@testable import Nimblurt

@MainActor
final class UpdateNotificationTests: XCTestCase {
    private var active = false
    private var allowed = true
    private var prompts = 0
    private var sent = [String]()
    private var removed = [String]()

    private func notifications(_ defaults: UserDefaults, installed: String = "6") -> UpdateNotifications {
        var client = UpdateNotificationClient()
        client.register = { _ in }
        client.isActive = { self.active }
        client.authorized = { request in
            if request { self.prompts += 1 }
            return self.allowed
        }
        client.post = { identifier, _ in self.sent.append(identifier) }
        client.remove = { self.removed.append($0) }
        let notifications = UpdateNotifications(defaults: defaults, installedBuild: installed, client: client)
        notifications.prepareForLaunch()
        return notifications
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw CancellationError() }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    func testOnlyAnExplicitOptInAsksForPermission() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        allowed = false
        let updates = notifications(defaults)
        updates.start {}
        updates.present(build: "7", version: "0.3.0 Beta 4")
        XCTAssertFalse(updates.enabled)
        XCTAssertEqual(prompts, 0)
        updates.setEnabled(true)
        try await waitFor { updates.denied }
        let reopened = notifications(defaults)
        reopened.start {}
        try await waitFor { reopened.denied }
        XCTAssertEqual(prompts, 1)
        XCTAssertTrue(sent.isEmpty)
        reopened.setEnabled(false)
        XCTAssertFalse(reopened.denied)
        XCTAssertFalse(notifications(defaults).enabled)
    }

    func testBackgroundDeliveryAndColdStartClickAreOncePerBuild() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let updates = notifications(defaults)
        updates.start {}
        updates.setEnabled(true)
        active = true
        updates.present(build: "7", version: "0.3.0 Beta 4")
        try await waitFor { self.prompts == 1 }
        XCTAssertTrue(sent.isEmpty)
        active = false
        for _ in 0..<3 { updates.present(build: "7", version: "0.3.0 Beta 4") }
        try await waitFor { !self.sent.isEmpty }
        let first = try XCTUnwrap(sent.first)
        let relaunched = notifications(defaults)
        var reviews = 0
        relaunched.review(identifier: first)
        relaunched.start { reviews += 1 }
        XCTAssertEqual(reviews, 1)
        relaunched.review(identifier: first)
        XCTAssertEqual(reviews, 1)
        XCTAssertEqual(removed, [first])
        relaunched.present(build: "7", version: "0.3.0 Beta 4")
        relaunched.present(build: "8", version: "0.3.0 Beta 5")
        try await waitFor { self.sent.count == 2 }
        XCTAssertNotEqual(first, sent.last)
        XCTAssertEqual(prompts, 1)
    }

    func testSuppressedOrAlreadyInstalledBuildCannotOpenAnUpdate() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let updates = notifications(defaults)
        updates.start { XCTFail("Unrelated or withdrawn notification") }
        updates.setEnabled(true)
        updates.present(build: "7", version: "0.3.0 Beta 4")
        try await waitFor { !self.sent.isEmpty }
        updates.review(identifier: "unrelated")
        updates.clear()
        updates.review(identifier: try XCTUnwrap(sent.first))
        updates.present(build: "8", version: "0.3.0 Beta 5")
        try await waitFor { self.sent.count == 2 }
        let installed = notifications(defaults, installed: "8")
        installed.start { XCTFail("Build already installed") }
        installed.review(identifier: try XCTUnwrap(sent.last))
        XCTAssertEqual(sent, removed)
    }

    func testStartingDictationWhileAuthorizingSuppressesDelivery() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let updates = notifications(defaults)
        updates.start {}
        updates.setEnabled(true)
        var eligibilityChecks = 0
        updates.present(build: "7", version: "0.3.0 Beta 4") {
            eligibilityChecks += 1
            return eligibilityChecks == 1
        }
        try await waitFor { eligibilityChecks == 2 }
        XCTAssertTrue(sent.isEmpty)
        updates.present(build: "7", version: "0.3.0 Beta 4")
        try await waitFor { self.sent.count == 1 }
    }
}
