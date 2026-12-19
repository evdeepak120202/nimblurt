import AVFoundation
import SwiftUI

struct PreferencesView: View {
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @State private var trusted = TextInsertion.isTrusted
    @AppStorage(SetupStage.storageKey) private var stage = SetupStage.welcome
    @State private var tab: Tab = .general

    private enum Tab: String, CaseIterable {
        case general = "General"
        case editing = "Editing"
        case privacy = "Privacy"
        case updates = "Updates"
    }

    var body: some View {
        @Bindable var library = library
        VStack(spacing: 14) {
            PageHeader("Settings") {
                Picker("Settings", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 352)
            }
            Form {
                switch tab {
                case .general:
                    Section {
                        AppearancePicker(placement: .settings).padding(.vertical, 5)
                        LoginItemToggle()
                        Text(
                            "⌘Q closes the window and keeps dictation available. Press ⌥⌘Q to quit Nimblurt."
                        )
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(
                            "Command Q closes the window and keeps dictation available. Press Option Command Q to quit Nimblurt."
                        )
                    }
                    Section("Recording") {
                        MicrophonePicker()
                        MicrophoneAccess()
                        Picker("Global shortcut", selection: $library.settings.talkKey) {
                            ForEach(TalkKey.allCases, id: \.self) { key in Text(key.title).tag(key) }
                        }
                        Picker("Shortcut behavior", selection: $library.settings.toggle) {
                            Text("Hold to talk").tag(false)
                            Text("Press to start and stop").tag(true)
                        }
                        if !library.settings.toggle {
                            Text("Double-tap the shortcut to speak hands-free. Tap again to finish.")
                                .foregroundStyle(.secondary)
                        }
                    }.disabled(session.isBusy)
                    Section("Text insertion") {
                        Picker("After dictation", selection: $library.settings.output) {
                            ForEach(OutputMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                        }
                        Toggle("Insert the last transcript with ⌃⌥V", isOn: $library.settings.canPlaceLast)
                            .disabled(session.isBusy)
                        if let problem = session.placementError {
                            Text(problem).foregroundStyle(Color.accentInk)
                        }
                        if library.settings.insertAutomatically || library.settings.canPlaceLast {
                            LabeledContent(TextInsertion.permissionName) {
                                if trusted {
                                    Label("Allowed", systemImage: "checkmark.circle")
                                } else {
                                    EnableInsertionButton()
                                }
                            }
                            if !trusted && library.settings.insertAutomatically {
                                Text(
                                    "When you use the shortcut, Nimblurt copies your transcript to the clipboard. Press ⌘V to paste."
                                )
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    Section {
                        Button("Run setup again…", systemImage: "arrow.counterclockwise") {
                            stage = .welcome
                        }.disabled(session.isBusy)
                    }
                case .editing:
                    Section("Transcript protection") {
                        Toggle(
                            "Protect numbers, links and email addresses",
                            isOn: $library.settings.protectsDetails)
                        Text(
                            "Keep the original wording if cleanup changes these details. Review the result before sending."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Section("Voice commands") {
                        Toggle("Spoken formatting and style commands", isOn: $library.settings.voiceCommands)
                        Text(
                            "Say “new line” or “new paragraph”. Start with “make this a list”, “make this formal” or “make this concise” to change style for one recording."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Toggle(
                            "Send Return when I end with “press enter”", isOn: $library.settings.returnCommand
                        )
                        if library.settings.returnCommand {
                            Text("Return can send a message or run a command in the current app.")
                                .foregroundStyle(Color.accentInk)
                        }
                    }
                case .updates:
                    UpdateSettings()
                case .privacy:
                    Section("History") {
                        Toggle("Keep transcript history on this Mac", isOn: $library.settings.keepHistory)
                        Text(
                            "History holds up to 500 original and edited transcripts. Turn it off to stop saving new entries. Delete existing entries in History."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Show data folder") {
                            let folder = LocalFiles.standard.directory
                            do {
                                try FileManager.default.createDirectory(
                                    at: folder, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
                                NSWorkspace.shared.open(folder)
                            } catch { library.issue = error.localizedDescription }
                        }
                    }
                    Section("Processing") {
                        LabeledContent("Speech", value: library.settings.currentModel(.speech))
                        LabeledContent("Text cleanup", value: library.settings.currentModel(.cleanup))
                        Text(
                            "Choose a provider in Models. Use App rules to keep specific apps on this Mac and exclude them from history."
                        )
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .id(tab)
            .formStyle(.grouped).scrollContentBackground(.hidden)
            .monitorInsertionAccess(
                $trusted, enabled: library.settings.insertAutomatically || library.settings.canPlaceLast)
        }
    }
}

private struct MicrophoneAccess: View {
    @State private var status = AVCaptureDevice.authorizationStatus(for: .audio)

    var body: some View {
        LabeledContent("Microphone access") {
            switch status {
            case .authorized:
                Label("Allowed", systemImage: "checkmark.circle")
            case .notDetermined:
                Button("Allow microphone") {
                    Task {
                        _ = await AVCaptureDevice.requestAccess(for: .audio)
                        status = AVCaptureDevice.authorizationStatus(for: .audio)
                    }
                }
            case .restricted:
                Label("Restricted", systemImage: "lock")
            default:
                HStack(spacing: 10) {
                    Text("Denied").foregroundStyle(.secondary)
                    Button("Open Settings…") {
                        PrivacyAction.microphone.perform()
                    }
                    .help("Allow Nimblurt in System Settings → Privacy & Security → Microphone.")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            status = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }
}

struct EnableInsertionButton: View {
    var body: some View {
        Button("Enable insertion") { TextInsertion.requestAccess() }
            .help(
                "Allow Nimblurt in System Settings → Privacy & Security → \(TextInsertion.permissionName) to insert text automatically."
            )
    }
}

extension View {
    /// System Settings can stay in front while the user grants access.
    /// Check only while the feature is enabled and permission is pending.
    @MainActor
    func monitorInsertionAccess(_ trusted: Binding<Bool>, enabled: Bool) -> some View {
        onChange(of: enabled, initial: true) {
            if enabled { trusted.wrappedValue = TextInsertion.isTrusted }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            if enabled { trusted.wrappedValue = TextInsertion.isTrusted }
        }
        .onChange(of: trusted.wrappedValue) {
            if enabled { TextInsertion.accessChanged(trusted.wrappedValue) }
        }
        .task(id: enabled && !trusted.wrappedValue) {
            guard enabled else { return }
            for _ in 0..<60 {
                guard !trusted.wrappedValue else { return }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                trusted.wrappedValue = TextInsertion.isTrusted
            }
        }
    }
}
