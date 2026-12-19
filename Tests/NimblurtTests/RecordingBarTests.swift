import SwiftUI
import XCTest

@testable import Nimblurt

@MainActor
final class RecordingBarTests: XCTestCase {
    func testMeterAdvancesDuringSilenceAndClampsInvalidInput() {
        var history = MicrophoneLevels()
        history.append(.nan)
        XCTAssertEqual(history.current, 0)
        history.append(-0.2)
        XCTAssertEqual(history.current, 0)
        history.append(1.2)
        XCTAssertEqual(history.current, 1)
        for _ in 0..<MicrophoneLevels.count { history.append(0) }
        XCTAssertEqual(history.samples.count, MicrophoneLevels.count)
        XCTAssertTrue(history.samples.allSatisfy { $0 == 0 })
    }

    func testFinishDoesNotTurnIntoCancelDuringTranscription() async throws {
        for theme in AppTheme.allCases { try await checkActions(theme: theme) }
    }

    private func checkActions(theme: AppTheme) async throws {
        _ = NSApplication.shared
        let frame = NSRect(origin: .zero, size: RecorderLayout.size)
        let window = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
        window.alphaValue = 0
        var finished = 0
        var cancelled = 0
        func bar(_ phase: DictationSession.Phase) -> some View {
            RecordingBar(
                phase: phase, startedAt: Date(), target: .app("Notes"), handsFree: false,
                levels: MicrophoneLevels(), finish: { finished += 1 }, cancel: { cancelled += 1 }
            )
            .environment(\.appTheme, theme)
        }
        let host = NSHostingView(rootView: bar(.recording))
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        func click(_ x: CGFloat) async throws {
            try await Task.sleep(for: .milliseconds(100))
            host.layoutSubtreeIfNeeded()
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: NSPoint(x: x, y: 32), modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
            }
            await Task.yield()
        }
        try await click(320)
        XCTAssertEqual(finished, 1)
        host.rootView = bar(.transcribing)
        try await click(320)
        XCTAssertEqual(finished, 1)
        XCTAssertEqual(cancelled, 0)
        try await click(273)
        XCTAssertEqual(cancelled, 1)
        host.rootView = bar(.delivering)
        try await click(273)
        XCTAssertEqual(cancelled, 1)
    }

    func testPanelStates() throws {
        _ = NSApplication.shared
        var signal = MicrophoneLevels()
        for sample: Float in [
            0.12, 0.26, 0.42, 0.27, 0.55, 0.83, 0.96, 0.76, 0.68, 0.78, 0.38, 0.23, 0.10, 0.22, 0.30,
            0.52, 0.43, 0.69, 0.84, 0.75, 0.95, 0.64, 0.42, 0.56, 0.34, 0.42, 0.31, 0.10, 0.03,
        ] { signal.append(sample) }
        for phase: DictationSession.Phase in [.starting, .recording, .transcribing, .editing, .delivering] {
            let view = RecordingBar(
                phase: phase, startedAt: Date().addingTimeInterval(-18),
                target: .app("Notes"), handsFree: true, levels: signal, finish: {}, cancel: {})
            try check(view, name: phase.rawValue)
        }
        let longName = RecordingBar(
            phase: .recording, startedAt: Date().addingTimeInterval(-605),
            target: .app("An editor with a very long application name"),
            handsFree: true, levels: MicrophoneLevels(), finish: {}, cancel: {})
        try check(longName.environment(\.dynamicTypeSize, .accessibility5), name: "Long name")
        try check(
            RecordingNotice(
                title: "Access needed", detail: "Paste with ⌘V", symbol: "lock",
                actionTitle: "Enable insertion",
                action: {}), name: "Access")
        try check(
            RecordingNotice(
                title: "Paste sent", detail: "Check the field", symbol: "paperplane", actionTitle: nil,
                action: {}), name: "Unconfirmed")
        try check(
            RecordingNotice(
                title: "Inserted at cursor", detail: nil, symbol: "checkmark.circle", actionTitle: nil,
                action: {}), name: "Inserted")
    }

    private func check(_ view: some View, name: String) throws {
        try render(view, name: name, appearance: .darkAqua)
        let glass = view.environment(\.appTheme, .glass)
        try render(glass, name: "Glass-" + name, appearance: .aqua)
        try render(glass, name: "Glass-" + name + "-dark", appearance: .darkAqua)
    }

    private func render(_ view: some View, name: String, appearance: NSAppearance.Name) throws {
        let host = NSHostingView(rootView: view)
        let frame = NSRect(origin: .zero, size: RecorderLayout.size)
        let window = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(host.fittingSize, frame.size, name)
        guard let path = ProcessInfo.processInfo.environment["NIMBLURT_PREVIEWS"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: frame))
        host.cacheDisplay(in: frame, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: URL(filePath: path).appending(path: name + ".png"))
    }
}
