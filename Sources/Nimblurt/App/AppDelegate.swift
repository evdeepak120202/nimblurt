import AppKit
import Observation

/// A login launch has no workspace view. The app owns the services that must
/// stay alive between window presentations, including the two global shortcuts.
@MainActor @Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    enum WindowRequest {
        case open, close
    }

    let library: Library
    let session: DictationSession
    let ollama = OllamaService()
    let localModels = LocalModels()
    let updates = Updates()
    let login = LoginItem()

    var windowRequest: WindowRequest?
    private var ready = false
    private var checkedServer = false

    override init() {
        let library = Library()
        self.library = library
        session = DictationSession(library: library)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let loginLaunch = LoginItem.launchedAtLogin
        let stage = UserDefaults.standard.string(forKey: SetupStage.storageKey)
        setReady(stage == SetupStage.complete.rawValue)
        if !loginLaunch {
            windowRequest = .open
        } else if #unavailable(macOS 15) {
            // Sonoma creates the first window automatically, even for a login item.
            windowRequest = .close
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windowRequest = .open
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        session.cancel()
        session.suspendShortcuts()
        ollama.stop()
        AudioWorkspace.close()
    }

    func setReady(_ complete: Bool) {
        guard ready != complete else { return }
        ready = complete
        updates.setInSetup(!complete)
        guard complete else {
            session.suspendShortcuts()
            return
        }
        session.endPractice()
        if library.settings.insertAutomatically { TextInsertion.accessChanged(TextInsertion.isTrusted) }
        session.registerShortcut()
        session.registerPlacement()
        updates.start { [session, localModels] in
            session.isBusy || localModels.downloading != nil
        }
        guard !checkedServer else { return }
        checkedServer = true
        if UserDefaults.standard.bool(forKey: "startLocalServer"), ollama.installed {
            ollama.start()
            Task { await localModels.refresh(waitForStart: true) }
        }
    }
}
