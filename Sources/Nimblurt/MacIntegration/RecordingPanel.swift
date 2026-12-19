import Accessibility
import SwiftUI

/// Keep the editor key, including when the user clicks Finish or Cancel.
@MainActor
final class RecordingPanel {
    private var panel: OverlayWindow?
    private var dismissal: Task<Void, Never>?

    var isVisible: Bool { panel?.isVisible == true }

    func show(_ session: DictationSession) {
        present(LiveRecordingBar(session: session), starting: true)
    }

    func report(_ delivery: Delivery, text: String, keptOriginal: Bool = false) {
        let inserted = delivery == .inserted
        notify(
            keptOriginal && inserted ? "Inserted original wording" : delivery.title,
            action: delivery.recovery == .enableInsertion ? .insertion : nil,
            copy: delivery.recovery == .offerCopy && !text.isEmpty ? text : nil,
            symbol: delivery.icon, duration: inserted ? 1.7 : 4)
    }

    func notify(
        _ message: String, action: PrivacyAction? = nil, copy: String? = nil,
        symbol: String? = nil, duration: Double = 4
    ) {
        let parts = message.components(separatedBy: " · ")
        let title = parts[0]
        let detail = parts.count > 1 ? parts.dropFirst().joined(separator: " · ") : nil
        let actionTitle = action?.title ?? (copy != nil ? "Copy text" : nil)
        let notice = RecordingNotice(
            title: title, detail: detail,
            symbol: symbol ?? (action == nil ? "info.circle" : "lock"),
            actionTitle: actionTitle
        ) { [weak self] in
            if let action {
                self?.hide(force: true)
                action.perform()
            } else if let copy {
                self?.copyTranscript(copy)
            }
        }
        present(notice, passive: actionTitle == nil)

        // Announce outcomes only, so spoken feedback never enters the recording.
        let announcement = [title, detail, actionTitle].compactMap { $0 }.joined(separator: ". ")
        AccessibilityNotification.Announcement(announcement).post()
        let timeout = actionTitle == nil ? duration : 10
        let seconds = NSWorkspace.shared.isVoiceOverEnabled ? timeout * 2 : timeout
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.hide(force: true)
        }
    }

    private func copyTranscript(_ text: String) {
        do {
            try TextInsertion.copyLocally(text, version: NSPasteboard.general.changeCount)
            notify(Delivery.copied.title, symbol: Delivery.copied.icon)
        } catch {
            notify("Copy unavailable · Try ⌃⌥V in a text field")
        }
    }

    func hide(force: Bool = false) {
        // Session reset follows delivery immediately. Keep the notice until its deadline.
        if !force && dismissal != nil { return }
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
    }

    private func present(_ content: some View, starting: Bool = false, passive: Bool = false) {
        dismissal?.cancel()
        dismissal = nil

        let window = panel ?? OverlayWindow(size: RecorderLayout.size)
        panel = window
        // Moving the pointer during dictation must not move the result to another display.
        if starting || !window.isVisible || window.screen == nil {
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
            guard let frame = screen?.visibleFrame else { return }
            window.setFrameOrigin(
                NSPoint(x: (frame.midX - window.frame.width / 2).rounded(), y: frame.minY + 36))
        }

        window.animationBehavior =
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .none : .utilityWindow
        window.ignoresMouseEvents = passive
        window.contentView = OverlayHost(rootView: ThemedRoot { content })
        if !window.isVisible { window.orderFrontRegardless() }
    }
}

private final class OverlayWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        isRestorable = false
        isExcludedFromWindowsMenu = true
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

private final class OverlayHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
