import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox
import OSLog

/// The recipient is chosen when recording starts. Never select a different
/// destination just because a model or the microphone took time to respond.
@MainActor
enum TextInsertion {
    struct Destination {
        let target: Result<InsertionTarget, Error>
        let clipboardVersion: Int
    }

    private static let log = Logger(subsystem: "app.nimblurt.mac", category: "Insertion")
    private static let promptKey = "insertionPermissionRequested"

    static var permissionName: String {
        if #available(macOS 27.3, *) { return "Accessibility" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    static var isTrusted: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }

    static func accessChanged(_ trusted: Bool) {
        log.notice("Automatic insertion access: \(trusted, privacy: .public)")
        if trusted { UserDefaults.standard.removeObject(forKey: promptKey) }
    }

    static func requestAccess() {
        let previouslyAsked = UserDefaults.standard.bool(forKey: promptKey)
        UserDefaults.standard.set(true, forKey: promptKey)
        if !AXIsProcessTrusted() {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        } else if !CGPreflightPostEventAccess() {
            _ = CGRequestPostEventAccess()
        }
        // macOS may silently ignore repeated requests after an earlier denial.
        if previouslyAsked && !isTrusted { PrivacyAction.open("Accessibility") }
    }

    static func destination(for pid: pid_t, mode: PasteMode = .automatic) -> Destination {
        Destination(
            target: Result { try InsertionTarget.capture(pid: pid, mode: mode) },
            clipboardVersion: NSPasteboard.general.changeCount)
    }

    static func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
    }

    static func insert(_ text: String, into destination: Destination, pressReturn: Bool) async throws {
        try Task.checkCancellation()
        do {
            let target = try destination.target.get()
            log.notice("Paste target: \(target.strategy, privacy: .public)")
            try await target.deliver(text, pressReturn: pressReturn)
            log.notice("Insertion confirmed")
        } catch let error as InsertionError {
            log.notice("Insertion status: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    /// A fallback belongs on this Mac only. Respect a copy made during dictation.
    static func recover(
        _ text: String, after error: InsertionError, version: Int,
        board: NSPasteboard = .general
    ) -> Bool {
        guard !text.isEmpty else { return false }
        switch error {
        case .secureInput, .returnFailed, .newerCopy, .clipboard, .unconfirmedAX, .windowOnly: return false
        case .unconfirmed: return true  // The temporary clipboard kept its contents.
        case .permission, .focusChanged, .noField: break
        }
        guard TemporaryClipboard.canBorrow(board) else { return false }
        return (try? copyLocally(text, version: version, board: board)) != nil
    }

    static func copyLocally(_ text: String, version: Int, board: NSPasteboard = .general)
        throws(InsertionError)
    {
        guard !IsSecureEventInputEnabled() else { throw .secureInput }
        guard board.changeCount == version else { throw .newerCopy }
        guard !text.isEmpty else { throw .clipboard }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        board.prepareForNewContents(with: .currentHostOnly)
        guard board.writeObjects([item]) else { throw .clipboard }
    }
}

enum InsertionError: LocalizedError {
    case permission, focusChanged, secureInput, noField, clipboard, unconfirmed, unconfirmedAX, windowOnly,
        newerCopy,
        returnFailed

    var errorDescription: String? {
        switch self {
        case .permission: "Enable text insertion to type directly into other apps."
        case .focusChanged: "The active app or text field changed."
        case .secureInput: "Secure input is active. Insertion and copying are paused."
        case .noField: "The app didn’t expose an editable text field."
        case .clipboard: "Couldn’t temporarily use the clipboard."
        case .windowOnly: "Paste was sent. This editor cannot confirm insertion."
        case .unconfirmed, .unconfirmedAX: "The app didn’t confirm the paste."
        case .newerCopy: "You copied something else, so the clipboard was left alone."
        case .returnFailed: "Text was inserted, but Return could not be sent."
        }
    }
}
