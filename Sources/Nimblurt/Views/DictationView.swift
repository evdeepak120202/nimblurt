import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct DictationView: View {
    @Binding var page: Page
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @Environment(\.appTheme) private var theme
    @State private var importing = false
    @State private var dragging = false
    @State var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var trusted = TextInsertion.isTrusted

    private var needsInsertionAccess: Bool { library.settings.insertAutomatically && !trusted }

    var body: some View {
        VStack(alignment: .leading, spacing: session.message == nil ? 20 : 11) {
            PageHeader("Dictation") { LanguageMenu().disabled(session.isBusy) }
            recordingControls

            if let message = session.message { Notice(message: message) { session.message = nil } }
            HStack {
                Text("Latest transcript").font(.system(size: 17, weight: .semibold)).foregroundStyle(
                    Color.headline)
                Spacer()
                Button("Import audio", systemImage: "square.and.arrow.down") { importing = true }
                    .disabled(session.isBusy)
                Divider().frame(height: 13).padding(.horizontal, 6)
                Button("View history") { page = .history }
                    .foregroundStyle(Color.accentInk)
            }
            .buttonStyle(.plain).foregroundStyle(Color.muted)
            .padding(.top, 4)
            if let entry = session.latest ?? library.history.first {
                TranscriptCard(entry: entry, receipt: session.delivery).id(entry.id)
            } else {
                emptyTranscript
            }
        }
        .overlay {
            if dragging {
                RoundedRectangle(cornerRadius: 14).strokeBorder(
                    Color.accentInk, style: StrokeStyle(lineWidth: 2, dash: [6]))
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !session.isBusy, urls.count == 1, let first = urls.first, first.isFileURL else {
                return false
            }
            session.importAudio(first)
            return true
        } isTargeted: {
            dragging = $0
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        }
        .onChange(of: session.phase) {
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        }
        .monitorInsertionAccess($trusted, enabled: library.settings.insertAutomatically)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.wav, .mpeg4Audio, .mp3, .aiff]) {
            result in
            switch result {
            case .success(let url): session.importAudio(url)
            case .failure(let error): session.message = error.localizedDescription
            }
        }
    }

    @ViewBuilder private var recordingControls: some View {
        let strip = ControlStrip { page = .models }.disabled(session.isBusy)
        if theme == .glass {
            VStack(spacing: 6) {
                VStack(spacing: -26) {
                    banner.clipShape(.rect(cornerRadius: 24))
                    strip.appGlass(cornerRadius: 22).padding(.horizontal, 14)
                }
                if needsInsertionAccess { insertionHint }
            }
        } else {
            VStack(spacing: 0) {
                banner
                strip
                if needsInsertionAccess { insertionHint }
            }
            .background(Color.paper)
            .clipShape(.rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.stroke))
        }
    }

    private var insertionHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard").accessibilityHidden(true)
            Text("Using the clipboard. Press **⌘V** to paste.")
                .accessibilityLabel("Press Command V after dictating in another app.")
            Spacer(minLength: 8)
            EnableInsertionButton()
                .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.accentInk)
                .disabled(session.isBusy)
        }
        .foregroundStyle(theme == .glass ? Color.secondary : Color.muted)
        .padding(.horizontal, 15).frame(height: 40)
        .background(theme == .glass ? Color.clear : Color.rail.opacity(0.65))
        .overlay(alignment: .top) { if theme == .classic { Divider() } }
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(
                !session.isBusy && microphone != .authorized
                    ? "Set up your microphone" : session.phase.rawValue
            )
            .font(.system(size: 28, weight: .semibold)).tracking(-0.8)
            if session.isRecording {
                HStack {
                    LevelMeter(levels: session.levels).frame(width: 81, height: 26)
                    Text(session.startedAt, style: .timer).monospacedDigit()
                }.frame(height: 26)
            } else if session.isBusy {
                ProgressView().controlSize(.small).frame(height: 26)
            } else {
                HStack(spacing: 6) {
                    Text(library.settings.toggle ? "Press" : "Hold")
                    ShortcutHint(key: library.settings.talkKey)
                    Text(library.settings.output == .review ? "to record" : "in any app")
                }.font(.system(size: 14)).frame(height: 26)
            }
            HStack(spacing: 18) {
                if !session.isBusy && microphone == .notDetermined {
                    Button("Allow microphone", systemImage: "mic.fill") {
                        Task {
                            _ = await AVCaptureDevice.requestAccess(for: .audio)
                            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
                        }
                    }.buttonStyle(ActionStyle(onDark: true))
                } else if !session.isBusy && microphone != .authorized {
                    Button("Open microphone settings", systemImage: "mic.slash") {
                        PrivacyAction.microphone.perform()
                    }.buttonStyle(ActionStyle(onDark: true))
                } else if !session.isBusy {
                    Button(
                        library.settings.output == .review ? "Start dictation" : "Record & copy",
                        systemImage: "mic.fill"
                    ) { session.startInWindow() }
                    .buttonStyle(ActionStyle(onDark: true))
                } else {
                    if session.isRecording {
                        Button("Finish", systemImage: "stop.fill") { session.finish() }
                            .buttonStyle(ActionStyle(onDark: true))
                    }
                    Button("Cancel") { session.cancel() }
                        .buttonStyle(.plain).frame(height: 41).disabled(session.phase == .delivering)
                        .keyboardShortcut(.cancelAction)
                }
            }.padding(.top, 9)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 30).frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: session.message == nil ? (needsInsertionAccess ? 202 : 222) : 172)
        .padding(.bottom, theme == .glass ? 20 : 0)
        .background(alignment: .trailing) {
            Image(nsImage: Artwork.landscape).resizable().aspectRatio(contentMode: .fill)
                .frame(
                    maxWidth: 760, maxHeight: theme == .glass ? 242 : 222,
                    alignment: theme == .glass ? .trailing : .center
                ).clipped().accessibilityHidden(true)
        }.background(Color(rgb: 0x122E40)).clipped()
    }

    @ViewBuilder private var emptyTranscript: some View {
        let placeholder = ViewThatFits(in: .vertical) {
            VStack(spacing: 13) {
                Image(systemName: "text.alignleft").font(.system(size: 24, weight: .medium))
                    .foregroundStyle(theme == .glass ? Color.accentInk : Color.muted)
                emptyTranscriptText
            }
            emptyTranscriptText
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        if theme == .glass {
            placeholder.framedGroup()
        } else {
            placeholder.background(Color.rail.opacity(0.55), in: .rect(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12).strokeBorder(
                        Color.stroke, style: .init(lineWidth: 1.2, dash: [5, 4])))
        }
    }

    private var emptyTranscriptText: some View {
        VStack(spacing: 9) {
            Text("Your first transcript will appear here").font(.system(size: 14, weight: .medium))
            Text("Record your voice or drop an audio file here, up to 10 minutes.")
                .foregroundStyle(Color.muted)
        }
    }
}

struct TranscriptCard: View {
    let entry: Entry
    var receipt: Delivery?
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @State private var original = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let receipt {
                HStack {
                    Label(receipt.title, systemImage: receipt.icon).foregroundStyle(Color.accentInk)
                        .help(receipt.explanation ?? receipt.title)
                    Spacer()
                    if library.settings.canPlaceLast && session.placementError == nil {
                        Text("Insert again with ⌃⌥V").foregroundStyle(Color.muted)
                    }
                }.font(.system(size: 12, weight: .medium))
            }
            ScrollView {
                Text(original ? entry.raw : entry.text)
                    .font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 14) {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                Text(entry.source).lineLimit(1)
                Spacer()
                if entry.raw != entry.text {
                    Toggle("Original", isOn: $original).toggleStyle(.checkbox)
                }
                if !library.history.contains(where: { $0.id == entry.id }) {
                    Button("Forget") { session.forget(entry.id) }.buttonStyle(.plain)
                        .help("Remove this unsaved transcript from memory.")
                }
                CopyButton(text: original ? entry.raw : entry.text)
            }
            .font(.system(size: 12)).foregroundStyle(Color.muted)
        }
        .padding(16).framedGroup()
    }
}
