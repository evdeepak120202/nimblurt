import Foundation
import Sparkle
import XCTest

@testable import Nimblurt

@MainActor
final class UpdatesTests: XCTestCase {
    func testReleaseSecurityPolicy() throws {
        let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources/Info.plist")
        let data = try Data(contentsOf: plist)
        let info = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "app.nimblurt.mac")
        XCTAssertEqual(
            info["SUFeedURL"] as? String,
            "https://raw.githubusercontent.com/evdeepak120202/nimblurt/updates/appcast.xml")
        let publicKey = try XCTUnwrap(info["SUPublicEDKey"] as? String)
        XCTAssertEqual(Data(base64Encoded: publicKey)?.count, 32)
        for key in ["SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SURequireFeedBundleIdentifier"]
        {
            XCTAssertEqual(info[key] as? Bool, true, key)
        }
        for key in [
            "SUAllowsKeyRotationBeforeExtraction", "SUAllowsPackageUpdates", "SUAllowsAutomaticUpdates",
            "SUEnableJavaScript", "SUEnableSystemProfiling",
        ] {
            XCTAssertEqual(info[key] as? Bool, false, key)
        }
        XCTAssertEqual(info["SUScheduledCheckInterval"] as? Int, 14_400)
        XCTAssertEqual(info["SUSignedFeedFailureExpirationInterval"] as? Int, 0)
        XCTAssertEqual(info["SUEnableAutomaticChecks"] as? Bool, true)
        XCTAssertFalse(AppRelease(info: info).supportsUpdates)
    }

    func testBetaChoiceSurvivesReopeningAndChangingBuilds() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let beta = AppRelease(info: ["NimblurtBeta": 2, "CFBundleShortVersionString": "0.3.0"])
        let stable = AppRelease(info: ["CFBundleShortVersionString": "0.3.0"])
        XCTAssertEqual(beta.title, "0.3.0 Beta 2")
        XCTAssertEqual(stable.title, "0.3.0")
        XCTAssertEqual(Updates(release: stable, defaults: defaults).allowedChannels, [])
        let updates = Updates(release: beta, defaults: defaults)
        XCTAssertEqual(updates.allowedChannels, ["beta"])
        updates.setIncludesBetas(false)
        XCTAssertEqual(Updates(release: beta, defaults: defaults).allowedChannels, [])
        updates.setIncludesBetas(true)
        XCTAssertEqual(Updates(release: stable, defaults: defaults).allowedChannels, ["beta"])
    }

    func testSourceBuildNeverStartsNetworkChecks() {
        let updates = Updates(release: AppRelease(info: [:]))
        updates.start { false }
        updates.setAutomatic(true)
        updates.check()
        XCTAssertFalse(updates.canCheck)
        XCTAssertFalse(updates.automatic)
        XCTAssertNil(updates.lastCheck)
    }

    func testSparkleRecognizesTheOptionalDelegateHooks() {
        let updates = Updates()
        for hook in [
            "allowedChannelsForUpdater:", "updater:mayPerformUpdateCheck:error:",
            "supportsGentleScheduledUpdateReminders", "updater:didFindValidUpdate:",
            "updaterDidNotFindUpdate:error:", "updater:userDidMakeChoice:forUpdate:state:",
            "updater:didFinishUpdateCycleForUpdateCheck:error:",
            "updater:shouldPostponeRelaunchForUpdate:untilInvokingBlock:",
        ] {
            XCTAssertTrue(updates.responds(to: NSSelectorFromString(hook)), hook)
        }
    }
}

extension UpdatesTests {
    func testLaunchChecksRespectTheLastAttempt() {
        let now = Date(timeIntervalSince1970: 10_000)
        XCTAssertTrue(UpdateStatus.isDueOnLaunch(lastAttempt: nil, now: now))
        XCTAssertTrue(UpdateStatus.isDueOnLaunch(lastAttempt: now.addingTimeInterval(-3600), now: now))
        XCTAssertFalse(UpdateStatus.isDueOnLaunch(lastAttempt: now.addingTimeInterval(-3599), now: now))
    }

    func testRestoredOffersRespectTheChannelAndInstalledBuild() {
        let beta = UpdateOffer(build: "10", version: "0.3.0 Beta 7", channel: "beta")
        let stable = UpdateOffer(build: "11", version: "0.3.0", channel: nil)
        XCTAssertTrue(beta.isEligible(after: "9", channels: ["beta"]))
        XCTAssertFalse(beta.isEligible(after: "9", channels: []))
        XCTAssertFalse(beta.isEligible(after: "10", channels: ["beta"]))
        XCTAssertFalse(beta.isEligible(after: "11", channels: ["beta"]))
        XCTAssertFalse(beta.isEligible(after: "local", channels: ["beta"]))
        XCTAssertTrue(stable.isEligible(after: "10", channels: []))
        XCTAssertTrue(stable.isEligible(after: "10", channels: ["beta"]))
    }

    func testLaterQuietsOnlyTheReviewedBuildAcrossLaunches() throws {
        let beta = UpdateOffer(build: "7", version: "0.3.0 Beta 4", channel: "beta")
        let next = UpdateOffer(build: "8", version: "0.3.0 Beta 5", channel: "beta")
        var status = UpdateStatus()
        status.remember(beta, later: false)
        XCTAssertTrue(status.shouldNotify(beta))
        status.remember(beta, later: true)
        let data = try JSONEncoder().encode(status)
        var restored = try JSONDecoder().decode(UpdateStatus.self, from: data)
        restored.remember(beta, later: false)
        XCTAssertEqual(restored.offer, beta)
        XCTAssertFalse(restored.shouldNotify(beta))
        restored.remember(next, later: false)
        XCTAssertTrue(restored.shouldNotify(next))
        XCTAssertFalse(restored.shouldNotify(beta))
    }

    func testFailureClearsTheOfferWithoutAdvancingTheSuccessDate() {
        var status = UpdateStatus()
        let lastSuccess = Date(timeIntervalSince1970: 42)
        status.recordSuccess(at: lastSuccess)
        status.remember(UpdateOffer(build: "7", version: "0.3.0 Beta 4", channel: "beta"), later: false)
        status.recordFailure()
        XCTAssertTrue(status.failed)
        XCTAssertEqual(status.lastSuccess, lastSuccess)
        XCTAssertNil(status.offer)
        status.recordSuccess()
        XCTAssertFalse(status.failed)
    }

    func testRestoringAnOfferRequiresVerificationAndOptOutClearsIt() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let release = AppRelease(info: ["NimblurtBeta": 3, "CFBundleVersion": "6", "NimblurtRelease": true])
        let updates = Updates(release: release, defaults: defaults)
        updates.remember(UpdateOffer(build: "7", version: "0.3.0 Beta 4", channel: "beta"), later: true)
        XCTAssertEqual(updates.availableVersion, "0.3.0 Beta 4")
        XCTAssertNil(Updates(release: release, defaults: defaults).availableVersion)
        updates.setInSetup(true)
        XCTAssertNil(updates.availableVersion)
        updates.setInSetup(false)
        XCTAssertEqual(updates.availableVersion, "0.3.0 Beta 4")
        updates.setIncludesBetas(false)
        XCTAssertNil(updates.availableVersion)
        updates.setIncludesBetas(true)
        XCTAssertNil(updates.availableVersion)
    }

    func testDeferredActionsRunOnceAndOnlyWhenIdle() async throws {
        let updates = Updates()
        var completions = 0
        updates.whenIdle { completions += 1 }
        XCTAssertEqual(completions, 1)
        updates.setInSetup(true)
        updates.whenIdle { completions += 1 }
        await Task.yield()
        XCTAssertEqual(completions, 1)
        updates.setInSetup(false)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(completions, 2)
        updates.setInSetup(true)
        updates.setInSetup(false)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(completions, 2)
    }
}
