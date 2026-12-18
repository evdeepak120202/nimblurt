import AppKit
import XCTest

@testable import Nimblurt

final class PasteFocusTests: XCTestCase {
    func testNativeTextAndCustomWebEditors() throws {
        for role in ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"] {
            XCTAssertEqual(try EditorTraits(role: role).classify(), .editor)
        }
        for role in ["AXWebArea", "AXGroup", "AXScrollArea", "AXUnknown"] {
            XCTAssertEqual(try EditorTraits(role: role).classify(), .container)
            XCTAssertEqual(try EditorTraits(role: role, hasCaret: true).classify(), .editor)
            XCTAssertEqual(try EditorTraits(role: role, editable: true).classify(), .editor)
        }
    }

    func testSecureAndDisabledControlsNeverBecomePasteTargets() {
        for role in ["AXTextArea", "AXGroup", "AXWebArea", "AXButton", "AXUnknown"] {
            XCTAssertThrowsError(try EditorTraits(role: role, secure: true, editable: true).classify()) {
                XCTAssertEqual($0 as? InsertionError, .secureInput)
            }
            XCTAssertThrowsError(try EditorTraits(role: role, enabled: false).classify()) {
                XCTAssertEqual($0 as? InsertionError, .noField)
            }
        }
        for role in ["AXButton", "AXLink", "AXMenuItem", "AXStaticText"] {
            XCTAssertEqual(try EditorTraits(role: role, hasCaret: true).classify(), .reject)
        }
    }

    func testFocusChangesNeverDowngradeToWindow() throws {
        let targets: [PasteFocus<Int>] = [.editor(1), .editor(2), .surface(1), .surface(2), .window]
        for previous in targets {
            for current in targets {
                if previous == current {
                    try previous.validate(against: current)
                } else {
                    XCTAssertThrowsError(try previous.validate(against: current)) {
                        XCTAssertEqual($0 as? InsertionError, .focusChanged)
                    }
                }
            }
        }
        XCTAssertNil(PasteFocus<Int>.window.editor)
        XCTAssertNil(PasteFocus<Int>.surface(3).editor)
    }

    func testPerAppCompatibilityCanBeEnabledAndRestricted() throws {
        var settings = Preferences()
        let chat = "com.openai.codex"
        let custom = "example.editor"
        XCTAssertTrue(settings.pasteMode(for: chat).allowsWindow(for: chat))
        XCTAssertFalse(settings.pasteMode(for: custom).allowsWindow(for: custom))
        settings.appRules = [
            AppRule(bundleID: chat, name: "Chat", pasteMode: .field),
            AppRule(bundleID: custom, name: "Custom", pasteMode: .window),
        ]
        let saved = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(Preferences.self, from: saved)
        XCTAssertFalse(restored.pasteMode(for: chat).allowsWindow(for: chat))
        XCTAssertTrue(restored.pasteMode(for: custom).allowsWindow(for: custom))
        XCTAssertEqual(restored.pasteMode(for: nil), .automatic)
    }

    @MainActor
    func testCustomEditorReceivesExactlyOnePasteWithNoMetrics() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("User copy", forType: .string)
        let target = NSTextView(frame: .zero)
        target.isRichText = false
        var sent = 0
        do {
            try await TemporaryClipboard.paste("Hello, world.", on: board) {
                nil
            } validate: {
            } send: {
                sent += 1
                XCTAssertTrue(target.readSelection(from: board, type: .string))
            } confirm: { _ in
                XCTFail("There is no confirmation signal")
            }
            XCTFail("An unverified paste must stop delivery before Return")
        } catch InsertionError.windowOnly {}
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(target.string, "Hello, world.")
        XCTAssertEqual(board.string(forType: .string), "User copy")
    }

    @MainActor
    func testWindowChangedWhilePreparingPaste() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("Keep this", forType: .string)
        do {
            try await TemporaryClipboard.paste("Private", on: board) {
                nil
            } validate: {
                throw InsertionError.focusChanged
            } send: {
                XCTFail("Never post after a focus change")
            } confirm: { _ in
                XCTFail()
            }
            XCTFail()
        } catch InsertionError.focusChanged {}
        XCTAssertEqual(board.string(forType: .string), "Keep this")
    }
}
