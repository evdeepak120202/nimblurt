import AppKit

/// Each permission is requested in the context of the operation it unlocks.
/// After denial macOS requires an explicit change in System Settings.
enum PrivacyAction {
    case insertion, microphone, speech

    var title: String {
        switch self {
        case .insertion: "Enable insertion"
        case .microphone, .speech: "Open Settings…"
        }
    }

    @MainActor
    func perform() {
        switch self {
        case .insertion: TextInsertion.requestAccess()
        case .microphone: Self.open("Microphone")
        case .speech: Self.open("SpeechRecognition")
        }
    }

    @MainActor
    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
