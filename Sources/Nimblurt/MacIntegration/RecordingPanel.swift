import SwiftUI

/// A nonactivating panel keeps the original app and text field focused.
@MainActor
final class RecordingPanel {
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    var isVisible: Bool { panel?.isVisible == true }

    func show(_ session: DictationSession) {
        present(RecordingBar(session: session))
    }

    func report(_ delivery: Delivery, text: String, keptOriginal: Bool = false) {
        switch delivery.recovery {
        case .enableInsertion: notify(delivery.title, action: .insertion)
        case .offerCopy where !text.isEmpty: notify(delivery.title, copy: text)
        default: notify(keptOriginal && delivery == .inserted ? "Inserted original wording" : delivery.title)
        }
    }

    func notify(_ message: String, action: PrivacyAction? = nil, copy: String? = nil) {
        present(
            HStack(spacing: 12) {
                Text(message).font(.system(size: 13, weight: .medium))
                if let action {
                    Button(action.title) { action.perform() }
                        .buttonStyle(.plain).foregroundStyle(Color(rgb: 0x97EDD5))
                } else if let copy {
                    Button("Copy text") { [weak self] in
                        do {
                            try TextInsertion.copyLocally(copy, version: NSPasteboard.general.changeCount)
                            self?.notify(Delivery.copied.title)
                        } catch {
                            self?.notify("Copy unavailable. Try ⌃⌥V in a text field.")
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(Color(rgb: 0x97EDD5))
                }
            })
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(action == nil && copy == nil ? 3 : 9))
            if !Task.isCancelled { self?.hide(force: true) }
        }
    }

    func hide(force: Bool = false) {
        if !force && dismissal != nil { return }
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }

    private func present(_ content: some View) {
        hide(force: true)
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let view = NSHostingView(
            rootView:
                content
                .foregroundStyle(.white)
                .padding(.horizontal, 18).frame(width: 378, height: 52)
                .background(Color(rgb: 0x122E40), in: Capsule()))
        let rect = NSRect(x: frame.midX - 189, y: frame.minY + 36, width: 378, height: 52)
        let window = NSPanel(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = view
        window.orderFrontRegardless()
        panel = window
    }
}

private struct RecordingBar: View {
    let session: DictationSession

    var body: some View {
        HStack(spacing: 13) {
            if session.isRecording {
                LevelMeter(level: session.level)
                Text(session.startedAt, style: .timer).monospacedDigit()
                if let app = session.activeApp {
                    Text(app).lineLimit(1).truncationMode(.tail).foregroundStyle(.white.opacity(0.8))
                }
                if session.handsFree { Image(systemName: "lock.fill") }
                Spacer()
                Button("Finish", systemImage: "stop.fill") { session.finish() }
            } else {
                ProgressView().controlSize(.small)
                Text(session.phase.rawValue)
                Spacer()
            }
            Button("Cancel", systemImage: "xmark") { session.cancel() }
                .labelStyle(.iconOnly).disabled(session.phase == .delivering)
        }
        .buttonStyle(.plain)
    }
}

struct LevelMeter: View {
    var level: Float
    @State private var peaks = Array(repeating: Float(0), count: 14)

    var body: some View {
        HStack(spacing: 3) {
            ForEach(peaks.indices, id: \.self) { index in
                Capsule().fill(Color(rgb: 0x83EFD3)).frame(width: 3, height: 4 + CGFloat(peaks[index]) * 22)
            }
        }
        .frame(height: 28)
        .onChange(of: level) { peaks = Array(peaks.dropFirst()) + [level] }
        .accessibilityLabel("Microphone level")
        .accessibilityValue("\(Int(level * 100)) percent")
    }
}
