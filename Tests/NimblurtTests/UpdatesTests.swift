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
        XCTAssertEqual(info["SUScheduledCheckInterval"] as? Int, 86_400)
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
            "updater:shouldPostponeRelaunchForUpdate:untilInvokingBlock:",
        ] {
            XCTAssertTrue(updates.responds(to: NSSelectorFromString(hook)), hook)
        }
    }
}
