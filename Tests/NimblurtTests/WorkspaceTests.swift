import SwiftUI
import XCTest

@testable import Nimblurt

@MainActor
final class WorkspaceTests: XCTestCase {
    /// Exercise the real SwiftUI layout with isolated storage. Set NIMBLURT_PREVIEWS
    /// to a local directory to export reference images during UI development.
    func testWorkspaceLayout() throws {
        for theme in AppTheme.allCases { try checkWorkspace(theme: theme) }
    }

    private func checkWorkspace(theme: AppTheme) throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(theme.rawValue, forKey: AppTheme.storageKey)
        let prefix = theme == .glass ? "Glass-" : ""
        _ = NSApplication.shared
        let storage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let library = Library(files: LocalFiles(directory: storage))
        let session = DictationSession(library: library)
        let service = OllamaService()
        for page in Page.allCases {
            let view = ThemedRoot { Workspace(page: .constant(page)) }
                .environment(library).environment(session).environment(service)
                .environment(LocalModels()).environment(Updates(defaults: defaults))
                .environment(LoginItem(service: PreviewLoginService())).defaultAppStorage(defaults)
            let controller = NSHostingController(rootView: view)
            let host = controller.view
            let bounds = NSRect(x: 0, y: 0, width: 1000, height: 680)
            let window = NSWindow(
                contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.frame = bounds
            host.layoutSubtreeIfNeeded()
            let minimum = controller.sizeThatFits(in: NSSize(width: 880, height: 610))
            XCTAssertLessThanOrEqual(minimum.width, 880, page.rawValue)
            XCTAssertLessThanOrEqual(minimum.height, 610, page.rawValue)
            if let path = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"] {
                try render(host, name: prefix + page.rawValue, directory: path)
                if page == .dictation || page == .models || theme == .glass {
                    window.appearance = NSAppearance(named: .darkAqua)
                    window.setContentSize(NSSize(width: 880, height: 610))
                    host.layoutSubtreeIfNeeded()
                    try render(host, name: prefix + page.rawValue + "-dark", directory: path)
                }
            }
            window.contentView = nil
        }
    }

    private func render(_ view: NSView, name: String, directory: String) throws {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(filePath: directory).appending(path: name + ".png"))
    }
}

extension WorkspaceTests {
    func testProviderEditorLayout() throws {
        _ = NSApplication.shared
        let storage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let library = Library(files: LocalFiles(directory: storage))
        for kind in ProviderKind.allCases {
            let view = ProviderEditor(profile: kind.preset(), isNew: false).environment(library)
            let host = NSHostingView(rootView: view)
            let bounds = NSRect(x: 0, y: 0, width: 530, height: 590)
            let window = NSWindow(
                contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.frame.size, bounds.size)
            if let folder = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"], kind == .ollama {
                try render(host, name: "Editor", directory: folder)
            }
            window.contentView = nil
        }
    }
}

extension WorkspaceTests {
    func testNavigationSymbolsExist() {
        for item in Page.allCases {
            XCTAssertNotNil(
                NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil), item.rawValue)
        }
    }

    func testCompactSetupAndCatalogs() async throws {
        _ = NSApplication.shared
        let storage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let library = Library(files: LocalFiles(directory: storage))
        let session = DictationSession(library: library)
        let models = LocalModels(discover: { ["llama3.2:3b"] })
        await models.refresh()
        let service = OllamaService()
        let layouts: [(String, AnyView)] = [
            ("Permissions", AnyView(DictationView(page: .constant(.dictation), microphone: .notDetermined))),
            ("Local", AnyView(ModelsView(tab: .local))),
            ("Connections", AnyView(ModelsView(tab: .connections))),
        ]
        for (name, content) in layouts {
            let view = content.environment(library).environment(session).environment(service).environment(
                models
            )
            .tint(.accentInk).background(Color.paper)
            let controller = NSHostingController(rootView: view)
            let bounds = NSRect(x: 0, y: 0, width: 609, height: 547)
            let window = NSWindow(
                contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = controller.view
            controller.view.frame = bounds
            controller.view.layoutSubtreeIfNeeded()
            let minimum = controller.sizeThatFits(in: bounds.size)
            XCTAssertLessThanOrEqual(minimum.width, bounds.width, name)
            XCTAssertLessThanOrEqual(minimum.height, bounds.height, name)
            if let folder = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"] {
                try render(controller.view, name: name, directory: folder)
            }
            window.contentView = nil
        }
    }
}

extension WorkspaceTests {
    func testSetupSequenceIsResumable() {
        var stage = SetupStage.welcome
        for expected in SetupStage.steps {
            XCTAssertEqual(stage.next, expected)
            XCTAssertEqual(expected.previous, stage)
            XCTAssertEqual(SetupStage(rawValue: expected.rawValue), expected)
            stage = expected
        }
        XCTAssertEqual(stage.next, .complete)
        XCTAssertEqual(SetupStage.complete.next, .complete)
    }

    func testSetupScreens() throws {
        for theme in AppTheme.allCases {
            try checkSetup(theme: theme)
            try checkSetup(theme: theme, needsApproval: true)
        }
    }

    private func checkSetup(theme: AppTheme, needsApproval: Bool = false) throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(theme.rawValue, forKey: AppTheme.storageKey)
        let prefix = (theme == .glass ? "Glass-Setup-" : "Setup-") + (needsApproval ? "Approval-" : "")
        let service = PreviewLoginService(status: needsApproval ? .requiresApproval : .notRegistered)
        _ = NSApplication.shared
        let storage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let library = Library(files: LocalFiles(directory: storage))
        let session = DictationSession(library: library)
        let initial = library.settings
        let requested = UserDefaults.standard.bool(forKey: "insertionPermissionRequested")
        let stages = needsApproval ? [.preferences] : [SetupStage.welcome] + SetupStage.steps
        for stage in stages {
            let view = ThemedRoot { SetupView(stage: .constant(stage)) }
                .environment(library).environment(session)
                .environment(LoginItem(service: service)).defaultAppStorage(defaults)
            let controller = NSHostingController(rootView: view)
            let host = controller.view
            let size = NSSize(width: 880, height: 610)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            let minimum = controller.sizeThatFits(in: size)
            XCTAssertLessThanOrEqual(minimum.width, size.width, stage.rawValue)
            XCTAssertLessThanOrEqual(minimum.height, size.height, stage.rawValue)
            if let folder = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"] {
                try render(host, name: prefix + stage.rawValue, directory: folder)
                window.setContentSize(NSSize(width: 1000, height: 680))
                window.appearance = NSAppearance(named: .darkAqua)
                host.layoutSubtreeIfNeeded()
                try render(host, name: prefix + stage.rawValue + "-dark", directory: folder)
            }
            window.contentView = nil
        }
        XCTAssertTrue(service.requests.isEmpty)
        XCTAssertEqual(UserDefaults.standard.bool(forKey: "insertionPermissionRequested"), requested)
        XCTAssertTrue(library.history.isEmpty)
        XCTAssertEqual(library.settings, initial)
        XCTAssertFalse(session.isBusy)
    }
}

extension WorkspaceTests {
    func testUpdateReminderInCompactWorkspace() throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let storage = FileManager.default.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: storage)
        }
        let library = Library(files: LocalFiles(directory: storage))
        let session = DictationSession(library: library)
        let release = AppRelease(info: [
            "NimblurtRelease": true, "CFBundleShortVersionString": "0.3.0", "NimblurtBeta": 3,
            "CFBundleVersion": "6",
        ])
        let updates = Updates(release: release, defaults: defaults)
        updates.remember(UpdateOffer(build: "7", version: "0.3.0 Beta 4", channel: "beta"), later: true)
        XCTAssertTrue(Artwork.updateMark.isTemplate)
        XCTAssertNotNil(Artwork.updateMark.tiffRepresentation)

        let layouts: [(String, AnyView, NSSize)] = [
            (
                "UpdateWorkspace", AnyView(Workspace(page: .constant(.dictation))),
                NSSize(width: 880, height: 610)
            ),
            (
                "UpdateSettings", AnyView(Form { UpdateSettings() }.formStyle(.grouped)),
                NSSize(width: 600, height: 480)
            ),
            (
                "UpdateRow",
                AnyView(UpdateSidebarRow(version: "0.3.0 Beta 4", action: {}).background(Color.rail)),
                NSSize(width: 174, height: 48)
            ),
        ]
        for (name, layout, size) in layouts {
            let view = layout.environment(library).environment(session).environment(OllamaService())
                .environment(LocalModels()).environment(updates).environment(
                    LoginItem(service: PreviewLoginService()))
            let controller = NSHostingController(rootView: view)
            let bounds = NSRect(origin: .zero, size: size)
            let window = NSWindow(
                contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = controller.view
            controller.view.frame = bounds
            controller.view.layoutSubtreeIfNeeded()
            let minimum = controller.sizeThatFits(in: size)
            XCTAssertLessThanOrEqual(minimum.width, size.width, name)
            XCTAssertLessThanOrEqual(minimum.height, size.height, name)
            if let folder = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"] {
                for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                    window.appearance = NSAppearance(named: appearance)
                    controller.view.layoutSubtreeIfNeeded()
                    try render(controller.view, name: name + "-" + appearance.rawValue, directory: folder)
                }
            }
            window.contentView = nil
        }
    }
}
