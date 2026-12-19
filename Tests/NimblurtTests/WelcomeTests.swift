import SwiftUI
import XCTest

@testable import Nimblurt

@MainActor
final class WelcomeTests: XCTestCase {
    /// Exercise both welcome actions in a fixed-size AppKit test window. This
    /// window stays off screen and the test never asks macOS for any access.
    func testWelcomeActions() async throws {
        for theme in AppTheme.allCases { try await checkActions(theme: theme) }
    }

    private func checkActions(theme: AppTheme) async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(theme.rawValue, forKey: AppTheme.storageKey)
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = Library(files: LocalFiles(directory: folder))
        let session = DictationSession(library: library)
        for (x, expected) in [(160.0, SetupStage.microphone), (300.0, .complete)] {
            var stage = SetupStage.welcome
            let selection = Binding(get: { stage }, set: { stage = $0 })
            let view = ThemedRoot { SetupView(stage: selection) }
                .environment(library).environment(session)
                .environment(LoginItem(service: PreviewLoginService())).defaultAppStorage(defaults)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            // SwiftUI ignores mouse events until AppKit orders the window.
            window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
            window.alphaValue = 0
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
            // Dispatch only to this test window, never the system event queue.
            let point = NSPoint(x: x, y: 235)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(60))
            }
            await Task.yield()
            XCTAssertEqual(stage, expected)
            XCTAssertFalse(session.isBusy)
            XCTAssertFalse(session.practicing)
            window.contentView = nil
        }
    }

}
