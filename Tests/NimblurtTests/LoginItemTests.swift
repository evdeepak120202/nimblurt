import AppKit
import ServiceManagement
import XCTest

@testable import Nimblurt

/// Offscreen previews and tests must never change this Mac's login items.
@MainActor
final class PreviewLoginService: LoginItemService {
    var status: SMAppService.Status
    var response: SMAppService.Status?
    var fails = false
    private(set) var requests: [Bool] = []

    init(status: SMAppService.Status = .notRegistered) {
        self.status = status
    }

    func register() throws { try change(true) }
    func unregister() throws { try change(false) }

    private func change(_ enabled: Bool) throws {
        requests.append(enabled)
        if let response { status = response }
        if fails { throw CocoaError(.userCancelled) }
        if response == nil { status = enabled ? .enabled : .notRegistered }
    }
}

@MainActor
final class LoginItemTests: XCTestCase {
    func testChangesRequireAnExplicitRequestAndAreIdempotent() {
        let service = PreviewLoginService()
        let item = LoginItem(service: service)
        item.refresh()
        XCTAssertTrue(service.requests.isEmpty)
        XCTAssertFalse(item.enabled)
        item.setEnabled(true)
        item.setEnabled(true)
        XCTAssertTrue(item.enabled)
        item.setEnabled(false)
        item.setEnabled(false)
        XCTAssertFalse(item.enabled)
        XCTAssertNil(item.issue)
        XCTAssertEqual(service.requests, [true, false])
    }

    func testApprovalAndRevocationTrackSystemSettingsWithoutRegisteringAgain() {
        let service = PreviewLoginService()
        let item = LoginItem(service: service)
        service.response = .requiresApproval
        item.setEnabled(true)
        XCTAssertTrue(item.needsApproval)
        XCTAssertFalse(item.enabled)
        XCTAssertFalse(item.canToggle)
        XCTAssertNil(item.issue)
        item.setEnabled(true)

        service.status = .enabled
        item.refresh()
        XCTAssertTrue(item.enabled)
        service.status = .requiresApproval
        item.refresh()
        XCTAssertFalse(item.enabled)
        XCTAssertEqual(service.requests, [true])

        service.response = nil
        item.setEnabled(false)
        XCTAssertFalse(item.needsApproval)
        XCTAssertTrue(item.canToggle)
        XCTAssertEqual(service.requests, [true, false])
    }

    func testFailureKeepsActualStatusAndAllowsRetry() {
        let service = PreviewLoginService()
        let item = LoginItem(service: service)
        service.fails = true
        item.setEnabled(true)
        XCTAssertFalse(item.enabled)
        XCTAssertNotNil(item.issue)
        service.fails = false
        item.setEnabled(true)
        XCTAssertTrue(item.enabled)
        XCTAssertNil(item.issue)
        service.fails = true
        item.setEnabled(false)
        XCTAssertTrue(item.enabled)
        XCTAssertNotNil(item.issue)
        service.status = .notRegistered
        item.refresh()
        XCTAssertFalse(item.enabled)
        XCTAssertNil(item.issue)
    }

    func testStatusTakesPriorityOverTheRegistrationResult() {
        let service = PreviewLoginService()
        let item = LoginItem(service: service)
        service.response = .notRegistered
        item.setEnabled(true)
        XCTAssertNotNil(item.issue)
        XCTAssertFalse(item.enabled)
        service.response = .requiresApproval
        service.fails = true
        item.setEnabled(true)
        XCTAssertTrue(item.needsApproval)
        XCTAssertNil(item.issue)
    }

    func testMissingServicesCannotRegister() {
        let service = PreviewLoginService(status: .notFound)
        for item in [LoginItem(service: nil), LoginItem(service: service)] {
            XCTAssertFalse(item.canToggle)
            item.setEnabled(true)
            XCTAssertFalse(item.enabled)
        }
        XCTAssertTrue(service.requests.isEmpty)
    }

    func testLoginLaunchIsDistinctFromManualOpenReopenAndServiceEvents() {
        func event(_ id: AEEventID, reason: AEKeyword?) -> NSAppleEventDescriptor {
            let event = NSAppleEventDescriptor(
                eventClass: kCoreEventClass, eventID: id, targetDescriptor: nil,
                returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
            )
            if let reason {
                event.setParam(NSAppleEventDescriptor(enumCode: reason), forKeyword: keyAEPropData)
            }
            return event
        }
        XCTAssertTrue(LoginItem.isLoginEvent(event(kAEOpenApplication, reason: keyAELaunchedAsLogInItem)))
        XCTAssertFalse(LoginItem.isLoginEvent(nil))
        XCTAssertFalse(LoginItem.isLoginEvent(event(kAEOpenApplication, reason: nil)))
        XCTAssertFalse(LoginItem.isLoginEvent(event(kAEOpenApplication, reason: keyAELaunchedAsServiceItem)))
        XCTAssertFalse(LoginItem.isLoginEvent(event(kAEReopenApplication, reason: keyAELaunchedAsLogInItem)))
    }
}
