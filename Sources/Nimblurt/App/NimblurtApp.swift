import SwiftUI

/// SceneBuilder doesn't support an availability check with an else branch.
/// Only the launch policy differs. All windows, menus and commands are shared.
@main
enum NimblurtApp {
    @MainActor static func main() {
        if #available(macOS 15, *) {
            MenuBarApp.main()
        } else {
            SonomaApp.main()
        }
    }
}

@available(macOS 15, *)
private struct MenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app

    var body: some Scene {
        AppScenes(app: app)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
    }
}

private struct SonomaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app
    var body: some Scene { AppScenes(app: app) }
}

private struct AppScenes: Scene {
    let app: AppDelegate
    @AppStorage(SetupStage.storageKey) private var stage = SetupStage.welcome
    @State private var page: Page = .dictation
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some Scene {
        Window("Nimblurt", id: "workspace") {
            ThemedRoot {
                if stage == .complete {
                    Workspace(page: $page)
                        .onAppear {
                            // Another app may have released a conflicting shortcut.
                            if app.session.shortcutError != nil { app.session.registerShortcut() }
                            if app.session.placementError != nil { app.session.registerPlacement() }
                        }
                        .onChange(of: app.library.settings.canPlaceLast) { app.session.registerPlacement() }
                        .onChange(of: app.library.settings.talkKey) { app.session.registerShortcut() }
                        .onChange(of: app.library.settings.toggle) { app.session.registerShortcut() }
                        .onDisappear { app.session.workspaceClosed() }
                } else {
                    SetupView(stage: $stage)
                }
            }
            .environment(app.library).environment(app.session).environment(app.ollama)
            .environment(app.localModels).environment(app.updates).environment(app.login)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 680)
        .windowResizability(.contentMinSize)
        .onChange(of: app.windowRequest, initial: true) {
            guard let request = app.windowRequest else { return }
            app.windowRequest = nil
            switch request {
            case .open: openWindow(id: "workspace")
            case .close: dismissWindow(id: "workspace")
            }
        }
        .onChange(of: stage) {
            if stage != .complete { page = .dictation }
            app.setReady(stage == .complete)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                if AppRelease.current.supportsUpdates { updateButton }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { show(.settings) }.keyboardShortcut(",").disabled(stage != .complete)
            }
            CommandGroup(replacing: .appTermination) {
                Button("Close Nimblurt Window") { dismissWindow(id: "workspace") }
                    .keyboardShortcut("q", modifiers: .command)
                Button("Quit Nimblurt") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: [.command, .option])
            }
            CommandMenu("Navigate") {
                ForEach(Array(Page.allCases.enumerated()), id: \.offset) { index, item in
                    Button(item.rawValue) { show(item) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                        .disabled(stage != .complete)
                }
            }
        }

        MenuBarExtra {
            if stage == .complete {
                if highlightedUpdate != nil {
                    updateButton
                    Divider()
                }
                DictationMenu(library: app.library, session: app.session, show: show)
                if AppRelease.current.supportsUpdates && highlightedUpdate == nil { updateButton }
            } else {
                Button("Continue setup…", systemImage: "arrow.right.circle") { show(.dictation) }
                if app.session.practicing && app.session.isBusy {
                    Button("Cancel practice", systemImage: "xmark.circle") { app.session.cancel() }
                }
            }
            Divider()
            Button("Quit Nimblurt", systemImage: "power") { NSApp.terminate(nil) }
        } label: {
            let status = MenuStatus(
                phase: app.session.phase, shortcutError: app.session.shortcutError != nil,
                version: highlightedUpdate)
            Image(nsImage: status.image).accessibilityLabel(status.label)
        }
    }

    private var readyForUpdates: Bool {
        stage == .complete && !app.session.isBusy && app.localModels.downloading == nil
    }

    private var highlightedUpdate: String? {
        guard AppRelease.current.supportsUpdates, readyForUpdates else { return nil }
        return app.updates.availableVersion
    }

    private var updateButton: some View {
        Button(action: app.updates.check) {
            if let version = highlightedUpdate {
                Label("Review Update to \(version)…", systemImage: "arrow.up.circle.fill")
            } else {
                Label("Check for Updates…", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .disabled(!readyForUpdates || !app.updates.canCheck)
    }

    private func show(_ destination: Page) {
        page = destination
        openWindow(id: "workspace")
        NSApp.activate(ignoringOtherApps: true)
    }
}
