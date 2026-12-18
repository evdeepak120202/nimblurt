import XCTest

@testable import Nimblurt

final class AppRuleTests: XCTestCase {
    private let notes = "example.notes"
    private let mail = "example.mail"

    private func serverPreferences() -> Preferences {
        var settings = Preferences()
        let speech = ProviderKind.whisperCpp.preset()
        let cleanup = ProviderKind.groq.preset()
        settings.providers = [speech, cleanup]
        settings.speechID = speech.id
        settings.editor = .server(cleanup.id)
        return settings
    }

    func testMatchingUsesBundleIdentifierAndDoesNotMutateDefaults() {
        var settings = serverPreferences()
        settings.appRules = [
            AppRule(bundleID: mail, name: "Editor", style: .formal, output: .review),
            AppRule(bundleID: notes, name: "Editor", output: .copy, skipHistory: true),
        ]
        let original = settings
        XCTAssertEqual(settings.forApplication(nil), original)
        XCTAssertEqual(settings.forApplication("example.notes.helper"), original)
        let email = settings.forApplication(mail)
        XCTAssertEqual(email.style, .formal)
        XCTAssertEqual(email.output, .review)
        XCTAssertTrue(email.keepHistory)
        let note = settings.forApplication(notes)
        XCTAssertEqual(note.output, .copy)
        XCTAssertFalse(note.keepHistory)
        XCTAssertEqual(note.style, settings.style)
        XCTAssertEqual(note.speechID, settings.speechID)
        XCTAssertEqual(note.editor, settings.editor)
        XCTAssertEqual(settings, original)
    }

    func testOnDeviceOnlyBypassesRemoteAndLocalServers() {
        var settings = serverPreferences()
        settings.appRules = [AppRule(bundleID: notes, name: "Notes", useOnDeviceOnly: true)]
        let local = settings.forApplication(notes)
        XCTAssertNil(local.speechID)
        XCTAssertNil(local.cleanup)
        XCTAssertEqual(local.editor, AppleEditor.available ? .apple : .none)
        XCTAssertEqual(local.providers, settings.providers)
        XCTAssertEqual(settings.forApplication(mail).routing, "Remote server")
    }

    func testOnDeviceOnlyNeverReenablesDisabledCleanup() {
        var settings = serverPreferences()
        settings.editor = .none
        settings.appRules = [AppRule(bundleID: notes, name: "Notes", useOnDeviceOnly: true)]
        XCTAssertEqual(settings.forApplication(notes).editor, .none)
    }

    func testSkipCleanupAlwaysWinsAndHistoryOptOutIsRespected() {
        var settings = serverPreferences()
        settings.keepHistory = false
        settings.appRules = [
            AppRule(bundleID: notes, name: "Notes", useOnDeviceOnly: true, skipCleanup: true),
            AppRule(bundleID: mail, name: "Mail", skipCleanup: true),
        ]
        let local = settings.forApplication(notes)
        XCTAssertNil(local.speechID)
        XCTAssertEqual(local.editor, .none)
        XCTAssertFalse(local.keepHistory)
        let noCleanup = settings.forApplication(mail)
        XCTAssertEqual(noCleanup.speechID, settings.speechID)
        XCTAssertEqual(noCleanup.editor, .none)
        XCTAssertFalse(noCleanup.keepHistory)
    }

    func testUnspecifiedStyleAndOutputFollowLaterDefaultChanges() throws {
        var settings = serverPreferences()
        settings.appRules = [AppRule(bundleID: notes, name: "Notes", skipHistory: true)]
        let data = try JSONEncoder().encode(settings)
        var restored = try JSONDecoder().decode(Preferences.self, from: data)
        XCTAssertEqual(restored.appRules, settings.appRules)
        restored.style = .concise
        restored.output = .copy
        let effective = restored.forApplication(notes)
        XCTAssertEqual(effective.style, .concise)
        XCTAssertEqual(effective.output, .copy)
        XCTAssertFalse(effective.keepHistory)
    }

    func testOutputOverrideClearsStaleInsertAndCopyFlags() {
        for original in OutputMode.allCases {
            var settings = Preferences()
            settings.output = original
            for mode in OutputMode.allCases {
                settings.appRules = [AppRule(bundleID: notes, name: "Notes", output: mode)]
                let effective = settings.forApplication(notes)
                XCTAssertEqual(effective.output, mode)
                XCTAssertEqual(effective.insertAutomatically, mode == .insert)
                XCTAssertEqual(effective.copyOnly, mode == .copy)
            }
        }
    }

    func testOlderPreferencesKeepReviewModeWhenAutomaticInsertionWasOff() throws {
        var older = Preferences()
        older.insertAutomatically = false
        let data = try JSONEncoder().encode(older)
        let restored = try JSONDecoder().decode(Preferences.self, from: data)
        XCTAssertNil(restored.appRules)
        XCTAssertNil(restored.copyOnly)
        XCTAssertEqual(restored.forApplication(notes).output, .review)
    }
}

extension AppRuleTests {
    func testMissingExternalIdentityHonorsPrivacyRules() {
        var settings = serverPreferences()
        settings.appRules = [
            AppRule(bundleID: notes, name: "Notes", useOnDeviceOnly: true),
            AppRule(bundleID: mail, name: "Mail", output: .review, skipHistory: true),
        ]
        let unknown = settings.forShortcut(nil)
        XCTAssertNil(unknown.speech)
        XCTAssertNil(unknown.cleanup)
        XCTAssertFalse(unknown.keepHistory)
        XCTAssertEqual(unknown.output, .review)
        XCTAssertEqual(settings.forShortcut(mail).routing, "Remote server")
        XCTAssertEqual(settings.forApplication(nil), settings)
    }
}
