import SwiftUI

/// Keep this a native menu so starting a recording doesn't focus a popover
/// in place of the user's editor. Never show a transcript in the menu.
struct DictationMenu: View {
    @Bindable var library: Library
    let session: DictationSession
    let show: (Page) -> Void

    var body: some View {
        if session.isBusy {
            Text(session.phase.rawValue)
            if session.isRecording {
                Button("Finish dictation", systemImage: "checkmark.circle") { session.finish() }
            }
            Button("Cancel dictation", systemImage: "xmark.circle") { session.cancel() }
                .disabled(session.phase == .delivering)
        } else {
            if session.shortcutError != nil {
                Button("Fix shortcut…", systemImage: "exclamationmark.triangle") { show(.settings) }
            } else {
                Text(
                    "\(library.settings.toggle ? "Press" : "Hold") \(library.settings.talkKey.title) to dictate"
                )
            }
            Button("Start dictation", systemImage: "waveform") { session.startFromMenu() }
        }
        if let entry = session.latest ?? library.history.first {
            Button("Insert last transcript", systemImage: "text.cursor") { session.placePrevious() }
                .disabled(session.isBusy)
            Button("Copy last transcript", systemImage: "doc.on.doc") { TextInsertion.copy(entry.text) }
        }
        Divider()
        Menu("After dictation", systemImage: "text.line.first.and.arrowtriangle.forward") {
            Picker("Default output", selection: $library.settings.output) {
                ForEach(OutputMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Button("App rules…", systemImage: Page.rules.symbol) { show(.rules) }
        }
        .disabled(session.isBusy)
        Menu("Microphone", systemImage: "mic") {
            MicrophonePicker().pickerStyle(.inline).environment(library)
        }.disabled(session.isBusy)
        Divider()
        Button("Open Nimblurt", systemImage: "macwindow") { show(.dictation) }
        Button("History", systemImage: Page.history.symbol) { show(.history) }
        Button("Models…", systemImage: Page.models.symbol) { show(.models) }
        Button("Settings…", systemImage: Page.settings.symbol) { show(.settings) }
    }
}

enum MenuStatus: Equatable {
    case ready, recording
    case working(String)
    case conflict
    case update(String)

    init(phase: DictationSession.Phase, shortcutError: Bool, version: String?) {
        if phase == .recording {
            self = .recording
        } else if phase != .idle {
            self = .working(phase.rawValue)
        } else if shortcutError {
            self = .conflict
        } else if let version {
            self = .update(version)
        } else {
            self = .ready
        }
    }

    @MainActor var image: NSImage {
        switch self {
        case .ready: Artwork.menuMark
        case .recording: Artwork.recordingMark
        case .working: Artwork.processingMark
        case .conflict: Artwork.conflictMark
        case .update: Artwork.updateMark
        }
    }

    var label: String {
        switch self {
        case .ready: "Nimblurt"
        case .recording: "Nimblurt, listening"
        case .working(let task): "Nimblurt, \(task)"
        case .conflict: "Nimblurt, shortcut unavailable"
        case .update(let version): "Nimblurt, update available, \(version)"
        }
    }
}
