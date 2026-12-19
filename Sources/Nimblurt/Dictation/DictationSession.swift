import AVFoundation
import AppKit
import Observation

@MainActor @Observable
final class DictationSession {
    enum Phase: String {
        case idle = "Ready to dictate"
        case starting = "Starting microphone"
        case recording = "Listening"
        case importing = "Reading audio"
        case transcribing = "Transcribing"
        case editing = "Cleaning up"
        case delivering = "Inserting text"
    }

    private let capture = SpeechCapture()
    private let shortcut = TalkShortcut()
    private let placeLast = PlaceLastShortcut()
    private(set) var placementError: String?
    private(set) var delivery: Delivery?
    private(set) var activeApp: String?
    private var external = false
    private let library: Library
    private var operation: Task<Void, Never>?
    private var stopWhenReady = false
    private let activity = RecordingPanel()
    private var destination: TextInsertion.Destination?
    private var copyVersion: Int?
    private var engine: DictationEngine?

    private(set) var phase = Phase.idle
    private(set) var levels = MicrophoneLevels()
    private(set) var handsFree = false
    private(set) var startedAt = Date()
    private(set) var latest: Entry?
    private(set) var practicing = false
    private(set) var practiceText: String?
    private(set) var practiceError: String?
    var message: String?
    var shortcutError: String?
    var isBusy: Bool { phase != .idle }
    var isRecording: Bool { phase == .recording }

    var recordingTarget: RecordingTarget {
        if engine?.settings.output == .review { return .review }
        if let destination, case .success = destination.target, let activeApp { return .app(activeApp) }
        if let destination, case .failure(let error) = destination.target,
            let reason = error as? InsertionError, case .secureInput = reason
        {
            return .secure
        }
        return .clipboard
    }

    init(library: Library) { self.library = library }

    func suspendShortcuts() {
        shortcut.unregister()
        placeLast.unregister()
    }

    /// Only the practice page installs this binding. Normal shortcuts are
    /// restored by the workspace once onboarding has closed.
    func armPractice() {
        guard !isBusy else { return }
        suspendShortcuts()
        activity.hide(force: true)
        practicing = true
        practiceError = nil
        let settings = library.settings
        do {
            try shortcut.register(
                settings.talkKey, toggle: settings.toggle,
                onStart: { [weak self] in
                    guard let self else { return }
                    guard practicing, NSApp?.isActive == true, !isBusy else {
                        shortcut.reset()
                        return
                    }
                    startPractice(fromShortcut: true)
                },
                onFinish: { [weak self] in
                    guard let self, practicing else { return }
                    finish()
                },
                onLock: { [weak self] in
                    guard let self, practicing, NSApp?.isActive == true, phase == .starting || isRecording
                    else { return }
                    handsFree = true
                })
        } catch { practiceError = error.localizedDescription }
    }

    func endPractice() {
        guard practicing else { return }
        shortcut.unregister()
        if isBusy { cancel() }
        practicing = false
        practiceText = nil
        practiceError = nil
    }

    func startPractice() { startPractice(fromShortcut: false) }

    private func startPractice(fromShortcut: Bool) {
        guard !isBusy else { return }
        if !practicing { armPractice() }
        record(practiceEngine(), fromShortcut: fromShortcut)
    }

    /// Runs the same private processing path on a fixture without registering
    /// a global shortcut or requesting microphone permission.
    func importPractice(_ file: URL) {
        guard !isBusy else { return }
        if !practicing {
            suspendShortcuts()
            practicing = true
        }
        processAudio(practiceEngine(), duration: 0, importedFile: file)
    }

    private func practiceEngine() -> DictationEngine {
        practiceText = nil
        practiceError = nil
        return DictationEngine(settings: Self.practiceSettings(from: library.settings))
    }

    /// Build a fresh configuration so no providers, phrases, app rules or
    /// custom prompts enter the onboarding exercise.
    static func practiceSettings(from current: Preferences) -> Preferences {
        var settings = Preferences()
        settings.deviceID = current.deviceID
        settings.locale = current.locale
        settings.editor = current.editor == .apple && AppleEditor.available ? .apple : .none
        settings.output = .review
        settings.keepHistory = false
        settings.voiceCommands = false
        settings.returnCommand = false
        return settings
    }

    func registerShortcut() {
        guard !isBusy, !practicing else { return }
        let settings = library.settings
        do {
            try shortcut.register(
                settings.talkKey, toggle: settings.toggle,
                onStart: { [weak self] in self?.startFromShortcut() },
                onFinish: { [weak self] in self?.finish() },
                onLock: { [weak self] in
                    guard let self, phase == .starting || isRecording else { return }
                    handsFree = true
                })
            shortcutError = nil
        } catch { shortcutError = error.localizedDescription }
    }

    func registerPlacement() {
        guard !practicing else { return }
        placeLast.unregister()
        placementError = nil
        guard library.settings.canPlaceLast else { return }
        do {
            try placeLast.register { [weak self] in self?.placePrevious() }
        } catch { placementError = error.localizedDescription }
    }

    private var frontApp: NSRunningApplication? {
        let app = NSWorkspace.shared.frontmostApplication
        return app?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : app
    }

    /// Reuse the existing transcript. No microphone, repeat model request or
    /// synthetic Return is needed, even when the first attempt failed.
    func placePrevious() {
        guard !isBusy, !practicing else { return }
        guard let entry = latest ?? library.history.first else {
            activity.notify("No transcript yet")
            return
        }
        guard let app = frontApp else {
            activity.notify("Click a text field in another app first")
            return
        }
        let target = TextInsertion.destination(
            for: app.processIdentifier, mode: library.settings.pasteMode(for: app.bundleIdentifier))
        phase = .delivering
        operation = Task {
            do {
                let result = try await Delivery.place(entry.text, at: target, pressReturn: false)
                try Task.checkCancellation()
                delivery = result
                activity.report(result, text: entry.text)
                reset()
            } catch { fail(error) }
        }
    }

    func startFromMenu() {
        guard !isBusy, !practicing else { return }
        begin(target: frontApp, fromShortcut: true)
        handsFree = true
    }

    private func startFromShortcut() {
        guard !isBusy else {
            if isRecording && handsFree { finish() } else { shortcut.reset() }
            return
        }
        begin(target: frontApp, fromShortcut: true)
    }

    /// Closing the workspace must never leave a live microphone without
    /// controls. Preserve the delivery mode captured when recording began.
    func workspaceClosed() {
        if !external && !practicing && engine != nil && !activity.isVisible {
            activity.show(self)
        }
    }

    func startInWindow() { begin(target: nil, fromShortcut: false) }

    private func begin(target: NSRunningApplication?, fromShortcut: Bool) {
        guard !isBusy, !practicing else { return }
        var settings =
            fromShortcut ? library.settings.forShortcut(target?.bundleIdentifier) : library.settings
        external = fromShortcut
        activeApp = target?.localizedName
        if settings.insertAutomatically, let target {
            destination = TextInsertion.destination(
                for: target.processIdentifier, mode: settings.pasteMode(for: target.bundleIdentifier))
        } else if settings.output != .review {
            // There is no external insertion target for recordings begun in this window.
            copyVersion = NSPasteboard.general.changeCount
        }
        if destination == nil { settings.returnCommand = false }
        delivery = nil
        message = nil
        record(DictationEngine(settings: settings), fromShortcut: fromShortcut)
    }

    private func record(_ engine: DictationEngine, fromShortcut: Bool) {
        self.engine = engine
        handsFree = !fromShortcut || engine.settings.toggle
        stopWhenReady = false
        phase = .starting
        if fromShortcut && !practicing {
            activity.show(self)
        } else {
            activity.hide(force: true)
        }
        operation = Task { [self] in
            do {
                let awaitingApproval = AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
                try await capture.start(deviceID: engine.settings.deviceID) { [weak self] sample in
                    guard let self, phase == .starting || isRecording else { return }
                    levels.append(sample)
                }
                try Task.checkCancellation()
                if awaitingApproval && stopWhenReady {
                    // A hold released to approve the prompt did not record speech.
                    capture.cancel()
                    let hint = "Microphone ready. Use the shortcut again."
                    if practicing { practiceError = hint } else { activity.notify(hint) }
                    reset()
                    return
                }
                startedAt = Date()
                phase = .recording
                if stopWhenReady { finish() }
            } catch { fail(error) }
        }
    }

    func finish() {
        if phase == .starting {
            stopWhenReady = true
            return
        }
        guard isRecording, let engine else { return }
        let duration = Date().timeIntervalSince(startedAt)
        shortcut.reset()
        processAudio(engine, duration: duration, importedFile: nil)
    }

    func importAudio(_ url: URL) {
        guard !isBusy, !practicing else { return }
        message = nil
        delivery = nil
        var settings = library.settings
        settings.returnCommand = false
        processAudio(DictationEngine(settings: settings), duration: 0, importedFile: url)
    }

    private func processAudio(_ engine: DictationEngine, duration: TimeInterval, importedFile: URL?) {
        phase = importedFile == nil ? .transcribing : .importing
        operation = Task { [self] in
            do {
                let file: URL
                if let importedFile {
                    file = try await AudioImport.normalize(importedFile)
                } else {
                    file = try await capture.stop()
                }
                let raw: String
                let seconds: TimeInterval
                do {
                    defer { try? FileManager.default.removeItem(at: file) }
                    try Task.checkCancellation()
                    seconds =
                        importedFile == nil
                        ? duration : Double(try AVAudioFile(forReading: file).length) / 16_000
                    phase = .transcribing
                    raw = try await engine.transcribe(file)
                }
                try Task.checkCancellation()
                if engine.settings.editor != .none { phase = .editing }
                let result = try await engine.process(raw)
                try Task.checkCancellation()
                if practicing {
                    practiceText = result.text
                    practiceError = result.warning
                } else {
                    try await deliver(result, duration: seconds, settings: engine.settings)
                }
                try Task.checkCancellation()
                reset()
            } catch { fail(error) }
        }
    }

    private func deliver(_ result: Transcript, duration: TimeInterval, settings: Preferences) async throws {
        message = result.warning
        if !result.text.isEmpty {
            let entry = Entry(
                text: result.text, raw: result.raw,
                source: settings.speech?.name ?? "Apple Speech", duration: duration)
            if settings.keepHistory { library.record(entry) }
            latest = entry
        }
        let resultStatus: Delivery
        if let destination {
            phase = .delivering
            resultStatus = try await Delivery.place(
                result.text, at: destination, pressReturn: result.pressReturn)
        } else if let copyVersion {
            do {
                try TextInsertion.copyLocally(result.text, version: copyVersion)
                resultStatus =
                    external && settings.insertAutomatically
                    ? Delivery(
                        title: "No target app · Paste with ⌘V",
                        explanation: "Focus another app before starting dictation.", icon: "macwindow")
                    : .copied
            } catch {
                resultStatus = .failure(error, copied: false)
            }
        } else {
            resultStatus = .saved
        }
        try Task.checkCancellation()
        delivery = resultStatus
        if external || activity.isVisible {
            activity.report(resultStatus, text: result.text, keptOriginal: result.warning != nil)
        }
    }

    func forget(_ id: UUID? = nil) {
        if id == nil || id == latest?.id {
            latest = nil
            delivery = nil
            if !isBusy { activity.hide(force: true) }
        }
    }

    func cancel() {
        operation?.cancel()
        capture.cancel()
        reset()
    }

    private func fail(_ error: Error) {
        guard !Task.isCancelled else { return }
        if practicing {
            practiceError = error.localizedDescription
            capture.cancel()
            reset()
            return
        }
        message = error.localizedDescription
        if activity.isVisible {
            switch error {
            case SpeechCaptureError.microphonePermission:
                activity.notify("Microphone access needed", action: .microphone)
            case SpeechCaptureError.speechPermission:
                activity.notify("Speech access needed", action: .speech)
            case SpeechCaptureError.noAudio, SpeechCaptureError.noWords:
                activity.notify("No speech detected. Try again.")
            default:
                activity.notify(
                    phase == .delivering
                        ? "Couldn’t insert. Try ⌃⌥V in a text field."
                        : "Dictation failed. Open Nimblurt for details.")
            }
        }
        capture.cancel()
        reset()
    }

    private func reset() {
        shortcut.reset()
        activity.hide()
        phase = .idle
        operation = nil
        engine = nil
        external = false
        activeApp = nil
        destination = nil
        copyVersion = nil
        handsFree = false
        levels = MicrophoneLevels()
    }
}
