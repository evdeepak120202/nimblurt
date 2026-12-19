import AVFoundation
import SwiftUI

struct PracticeStep: View {
    let complete: () -> Void
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var instruction: String {
        if microphone != .authorized {
            return "Allow the microphone to try a sentence here, or finish setup and import audio later."
        }
        if session.practiceText != nil {
            switch library.settings.output {
            case .insert: return "After setup, click a text field in another app and use the same shortcut."
            case .copy: return "After setup, use the same shortcut to dictate, then press ⌘V to paste."
            case .review: return "After setup, review each recording in Nimblurt before you paste it."
            }
        }
        return library.settings.toggle
            ? "Press the shortcut, say a sentence, then press it again to stop."
            : "Hold the shortcut, say a sentence, then release to see your words here."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                title: session.practiceText == nil ? "Give it a try" : "You’ve got it", detail: instruction)
            HStack(spacing: 14) {
                ShortcutHint(key: library.settings.talkKey).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white).padding(10)
                    .background(Color(rgb: 0x122E40), in: .rect(cornerRadius: 9))
                Spacer()
                if session.isBusy {
                    if session.isRecording {
                        Button("Finish") { session.finish() }
                    }
                    Button("Cancel") { session.cancel() }
                } else if microphone == .authorized {
                    Button(session.practiceText == nil ? "Record" : "Try again", systemImage: "mic") {
                        session.startPractice()
                    }.buttonStyle(.borderless)
                } else {
                    Button("Allow microphone") { requestAccess() }.buttonStyle(.borderless)
                }
            }
            exercise
            if let error = session.practiceError {
                Text(error).foregroundStyle(Color.muted).lineLimit(3).help(error)
            } else {
                Label("Practice stays on this Mac, out of History and the clipboard.", systemImage: "lock")
                    .font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            }
            Button(session.practiceText == nil ? "Finish setup" : "Open Nimblurt", action: complete)
                .buttonStyle(ActionStyle()).disabled(session.isBusy)
        }
        .onAppear { if NSApplication.shared.isActive { session.armPractice() } }
        .onDisappear { session.endPractice() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
            if !session.isBusy { session.armPractice() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) {
            _ in
            guard session.practicing else { return }
            if session.isRecording || session.phase == .starting { session.cancel() }
            session.suspendShortcuts()
        }
        .onChange(of: session.phase) {
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }

    private var exercise: some View {
        Group {
            if session.isRecording {
                HStack(spacing: 14) {
                    LevelMeter(levels: session.levels).frame(width: 81, height: 26)
                    Text("Listening…").fontWeight(.medium).foregroundStyle(.white)
                }
            } else if session.isBusy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(session.phase.rawValue)
                }
            } else if let text = session.practiceText {
                ScrollView {
                    Text(text).frame(maxWidth: .infinity, alignment: .leading)
                        .font(.system(size: 17, weight: .medium)).lineSpacing(3)
                }
            } else {
                Text("Try saying “Let’s meet on Friday morning.”")
                    .font(.system(size: 16)).foregroundStyle(Color.muted)
            }
        }
        .padding(18).frame(maxWidth: .infinity, minHeight: 92, maxHeight: 105, alignment: .leading)
        .background(session.isRecording ? Color(rgb: 0x122E40) : Color.rail, in: .rect(cornerRadius: 12))
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: session.phase)
    }

    private func requestAccess() {
        guard microphone == .notDetermined else {
            PrivacyAction.microphone.perform()
            return
        }
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }
}
