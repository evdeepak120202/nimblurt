import AVFoundation
import SwiftUI

struct MicrophoneStep: View {
    let advance: () -> Void
    @State private var access = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            SetupIcon(symbol: access == .authorized ? "mic.fill" : "mic")
            SetupHeading(
                title: access == .authorized ? "Your mic is ready" : "Let Nimblurt hear you",
                detail:
                    "Nimblurt uses your microphone only when you start recording. You can stop or cancel at any time."
            )
            if access == .authorized {
                VStack(alignment: .leading, spacing: 12) {
                    SetupCheck("Microphone allowed")
                    MicrophonePicker().frame(maxWidth: .infinity, alignment: .leading)
                }
                Button("Continue", action: advance).buttonStyle(ActionStyle()).keyboardShortcut(
                    .defaultAction)
            } else {
                if access == .denied || access == .restricted {
                    Text(
                        access == .denied
                            ? "Enable Nimblurt in Privacy & Security → Microphone, then come back here."
                            : "This Mac restricts microphone use. You can still import audio files."
                    )
                    .fixedSize(horizontal: false, vertical: true).foregroundStyle(Color.muted)
                }
                HStack(spacing: 18) {
                    if access != .restricted {
                        Button(access == .denied ? "Open Settings…" : "Allow microphone", action: request)
                            .buttonStyle(ActionStyle()).disabled(asking)
                    }
                    Button("Set up later", action: advance).buttonStyle(.plain).foregroundStyle(Color.muted)
                        .disabled(asking)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            access = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }

    private func request() {
        guard access == .notDetermined else {
            PrivacyAction.microphone.perform()
            return
        }
        asking = true
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            access = AVCaptureDevice.authorizationStatus(for: .audio)
            asking = false
        }
    }
}

struct TypingStep: View {
    let advance: () -> Void
    @Environment(Library.self) private var library
    @State private var allowed = TextInsertion.isTrusted
    @State private var requested = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SetupIcon(symbol: "text.cursor")
            SetupHeading(
                title: allowed ? "Ready to type" : "Type at the cursor",
                detail:
                    "To paste your words into the field where you started, Nimblurt needs permission to interact with other apps."
            )
            if allowed {
                SetupCheck("Text insertion allowed")
                Text("If you move to another field, press ⌃⌥V there to place your last transcript.")
                    .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 11) {
                    Label("Open Privacy & Security in System Settings.", systemImage: "1.circle")
                    Label("Choose \(TextInsertion.permissionName).", systemImage: "2.circle")
                    Label("Turn on Nimblurt, then return here.", systemImage: "3.circle")
                }.fixedSize(horizontal: false, vertical: true)
                if requested {
                    Text(
                        "If the switch is already on, choose Quit Nimblurt from the menu bar, then reopen the app."
                    )
                    .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 18) {
                if allowed {
                    Button("Use automatic insertion") { choose(.insert) }
                        .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
                } else {
                    Button(requested ? "Open Settings…" : "Enable insertion") {
                        requested = true
                        TextInsertion.requestAccess()
                    }.buttonStyle(ActionStyle())
                }
                Button("Copy instead") { choose(.copy) }
                    .buttonStyle(.plain).foregroundStyle(Color.muted)
            }
        }.monitorInsertionAccess($allowed, enabled: true)
    }

    private func choose(_ mode: OutputMode) {
        library.settings.output = mode
        advance()
    }
}

struct SetupIcon: View {
    var symbol: String
    var body: some View {
        Image(systemName: symbol).font(.system(size: 38, weight: .medium))
            .foregroundStyle(Color.accentInk).accessibilityHidden(true)
    }
}

struct SetupCheck: View {
    let label: String
    init(_ label: String) { self.label = label }
    var body: some View {
        Label(label, systemImage: "checkmark.circle.fill")
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.accentInk)
    }
}
