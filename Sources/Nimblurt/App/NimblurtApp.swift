import SwiftUI

@main
@MainActor
struct NimblurtApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var library: Library
    @State private var session: DictationSession
    @State private var ollama = OllamaService()
    @State private var updates = Updates()
    @State private var localModels = LocalModels()
    @AppStorage("startLocalServer") private var startLocalServer = false
    @State private var didCheckServer = false
    @AppStorage(SetupStage.storageKey) private var stage = SetupStage.welcome
    @State private var page: Page = .dictation
    @Environment(\.openWindow) private var openWindow

    init() {
        let library = Library()
        _library = State(initialValue: library)
        _session = State(initialValue: DictationSession(library: library))
    }

    var body: some Scene {
        Window("Nimblurt", id: "workspace") {
            Group {
                if stage == .complete {
                    Workspace(page: $page)
                        .onAppear(perform: enterWorkspace)
                        .onChange(of: library.settings.canPlaceLast) { session.registerPlacement() }
                        .onChange(of: library.settings.talkKey) { session.registerShortcut() }
                        .onChange(of: library.settings.toggle) { session.registerShortcut() }
                } else {
                    SetupView(stage: $stage)
                        .onAppear {
                            updates.setInSetup(true)
                            page = .dictation
                            if !session.practicing { session.suspendShortcuts() }
                        }
                }
            }
            .environment(library).environment(session).environment(ollama).environment(localModels)
            .environment(updates)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) {
                _ in
                session.cancel()
                ollama.stop()
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 680)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                if AppRelease.current.supportsUpdates { updateButton }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { show(.settings) }.keyboardShortcut(",").disabled(stage != .complete)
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
            if stage != .complete {
                Button("Continue setup…") { show(.dictation) }
                if session.practicing && session.isBusy { Button("Cancel practice") { session.cancel() } }
            } else {
                if highlightedUpdate != nil {
                    updateButton
                    Divider()
                }
                Button("Open Nimblurt") { show(.dictation) }
                if session.isBusy {
                    if session.isRecording { Button("Finish dictation") { session.finish() } }
                    Button("Cancel dictation") { session.cancel() }
                } else {
                    Button("Start dictation") {
                        session.startFromMenu()
                    }
                }
                if let entry = session.latest ?? library.history.first {
                    Button("Insert last transcript") { session.placePrevious() }.disabled(session.isBusy)
                    Button("Copy last transcript") { TextInsertion.copy(entry.text) }
                }
                Divider()
                if AppRelease.current.supportsUpdates && highlightedUpdate == nil { updateButton }
                Button("Models…") { show(.models) }
                Button("Settings…") { show(.settings) }
            }
            Divider()
            Button("Quit Nimblurt") {
                session.cancel()
                ollama.stop()
                NSApp.terminate(nil)
            }
        } label: {
            if session.isBusy {
                Image(systemName: session.isRecording ? "record.circle.fill" : "ellipsis.circle")
                    .accessibilityLabel("Nimblurt, \(session.phase.rawValue)")
            } else if let version = highlightedUpdate {
                Image(nsImage: Artwork.updateMark)
                    .accessibilityLabel("Nimblurt, update available, \(version)")
            } else {
                Image(nsImage: Artwork.mark).accessibilityLabel("Nimblurt")
            }
        }
    }

    private var readyForUpdates: Bool {
        stage == .complete && !session.isBusy && localModels.downloading == nil
    }

    private var highlightedUpdate: String? {
        guard AppRelease.current.supportsUpdates, readyForUpdates else { return nil }
        return updates.availableVersion
    }

    private var updateButton: some View {
        Button(action: updates.check) {
            if stage == .complete, let version = updates.availableVersion {
                Label("Review Update to \(version)…", systemImage: "arrow.up.circle.fill")
            } else {
                Text("Check for Updates…")
            }
        }
        .disabled(!readyForUpdates || !updates.canCheck)
    }

    private func enterWorkspace() {
        updates.setInSetup(false)
        updates.start { [session, localModels] in
            session.isBusy || localModels.downloading != nil
        }
        session.endPractice()
        if library.settings.insertAutomatically { TextInsertion.accessChanged(TextInsertion.isTrusted) }
        session.registerShortcut()
        session.registerPlacement()
        if !didCheckServer && startLocalServer && ollama.installed {
            ollama.start()
            Task { await localModels.refresh(waitForStart: true) }
        }
        didCheckServer = true
    }

    private func show(_ destination: Page) {
        page = destination
        openWindow(id: "workspace")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        AudioWorkspace.close()
    }
}
