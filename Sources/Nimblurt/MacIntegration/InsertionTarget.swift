import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox

/// Only offsets and lengths are observed. Never request the contents of the destination.
struct InsertionMetrics {
    let selection: NSRange?
    let characterCount: Int?

    func confirms(_ text: String, after result: Self) -> Bool {
        let inserted = text.utf16.count
        guard inserted > 0 else { return false }
        var changed = false
        if let before = characterCount, let after = result.characterCount {
            let removed = selection?.length ?? 0
            guard before >= removed, after >= 0, after - before == inserted - removed else { return false }
            changed = before != after
        }
        if let before = selection, let after = result.selection {
            guard after.length == 0, after.location - before.location == inserted else { return false }
            changed = true
        }
        return changed
    }
}

@MainActor
struct InsertionTarget {
    private let pid: pid_t
    private let app: AXUIElement
    private let window: PasteWindow
    private let focus: PasteFocus<AXUIElement>
    private let mode: PasteMode
    private let allowsOpaqueWindow: Bool
    private let isElectron: Bool

    var strategy: String {
        switch focus {
        case .editor: "field"
        case .surface: "custom editor"
        case .window: "window"
        }
    }

    static func capture(pid: pid_t, mode: PasteMode) throws -> Self {
        try Task.checkCancellation()
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier == pid else {
            throw InsertionError.focusChanged
        }
        guard !IsSecureEventInputEnabled() else { throw InsertionError.secureInput }
        guard authorized(front) else { throw InsertionError.permission }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        let isElectron =
            front.bundleURL.map {
                FileManager.default.fileExists(
                    atPath: $0.appending(path: "Contents/Frameworks/Electron Framework.framework").path)
            } ?? false
        // Electron may withhold its window and editor until assistive access is enabled.
        if isElectron, (try? app.attribute("AXManualAccessibility") as? Bool) != true {
            _ = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let window = try app.focusedWindow(pid: pid)
        let opaque = mode.allowsWindow(for: front.bundleIdentifier)
        let focus = try app.pasteFocus(pid: pid, mode: mode, allowsOpaqueWindow: opaque)
        return Self(
            pid: pid, app: app, window: window, focus: focus, mode: mode, allowsOpaqueWindow: opaque,
            isElectron: isElectron)
    }

    func deliver(_ text: String, pressReturn: Bool) async throws {
        try checkFocus()
        if !text.isEmpty {
            if CGPreflightPostEventAccess() {
                do {
                    try await paste(text)
                } catch InsertionError.clipboard {
                    // Clipboard preparation failed before any key was posted.
                    try await replaceSelection(text, unavailable: .clipboard)
                }
            } else {
                try await replaceSelection(text, unavailable: .permission)
            }
        }
        if pressReturn {
            guard focus.editor != nil else { throw InsertionError.noField }
            do {
                try checkFocus()
                guard CGPreflightPostEventAccess() else { throw InsertionError.permission }
                try send(kVK_Return, flags: [])
            } catch is InsertionError where !text.isEmpty {
                // The paste was confirmed. Don't suggest a second paste if only Return failed.
                throw InsertionError.returnFailed
            }
        }
    }

    private func paste(_ text: String) async throws {
        try await TemporaryClipboard.paste(text, on: .general) {
            focus.editor?.metrics()
        } validate: {
            // Clipboard authorization can move focus. Revalidate just before posting.
            try checkFocus()
            guard CGPreflightPostEventAccess() else { throw InsertionError.permission }
        } send: {
            try send(kVK_ANSI_V, flags: .maskCommand)
        } confirm: { before in
            try await confirm(text, since: before, failure: .unconfirmed)
        }
    }

    /// Never retry a key event or AX write. Either can succeed asynchronously.
    private func replaceSelection(_ text: String, unavailable: InsertionError) async throws {
        guard let field = focus.editor else { throw unavailable }
        let role = try field.attribute(kAXRoleAttribute) as? String
        guard !isElectron, role == kAXTextAreaRole || role == kAXTextFieldRole,
            field.writable(kAXSelectedTextAttribute)
        else { throw unavailable }
        let before = field.metrics()
        try checkFocus()
        switch AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString) {
        case .success, .cannotComplete: try await confirm(text, since: before, failure: .unconfirmedAX)
        case .apiDisabled: throw InsertionError.permission
        default: throw InsertionError.noField
        }
    }

    private func confirm(_ text: String, since before: InsertionMetrics, failure: InsertionError) async throws
    {
        guard let field = focus.editor, before.selection != nil || before.characterCount != nil else {
            throw failure
        }
        let deadline = ContinuousClock.now + .milliseconds(600)
        repeat {
            try checkFocus()
            if before.confirms(text, after: field.metrics()) { return }
            try await Task.sleep(for: .milliseconds(60))
        } while ContinuousClock.now < deadline
        throw failure
    }

    private static func authorized(_ target: NSRunningApplication) -> Bool {
        #if compiler(>=6.4.4)
            if #available(macOS 27.3, *), let id = target.bundleIdentifier {
                let option = kAXTrustedCheckOptionTargetBundleIdentifier as String
                return AXIsProcessTrustedWithOptions([option: id] as CFDictionary)
            }
        #endif
        return AXIsProcessTrusted()
    }

    private func checkFocus() throws {
        try Task.checkCancellation()
        guard !IsSecureEventInputEnabled() else { throw InsertionError.secureInput }
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier == pid else {
            throw InsertionError.focusChanged
        }
        guard Self.authorized(front) else { throw InsertionError.permission }
        guard try window == app.focusedWindow(pid: pid) else { throw InsertionError.focusChanged }
        let current = try app.pasteFocus(pid: pid, mode: mode, allowsOpaqueWindow: allowsOpaqueWindow)
        try focus.validate(against: current)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { throw InsertionError.focusChanged }
    }

    private func send(_ key: Int, flags: CGEventFlags) throws {
        guard !IsSecureEventInputEnabled() else { throw InsertionError.secureInput }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: false)
        else { throw InsertionError.noField }
        down.flags = flags
        up.flags = flags
        down.postToPid(pid)
        up.postToPid(pid)
    }
}

extension AXUIElement {
    func attribute(_ name: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(self, name as CFString, &value) {
        case .success: return value
        case .attributeUnsupported, .noValue, .notImplemented: return nil
        case .apiDisabled: throw InsertionError.permission
        default: throw InsertionError.noField
        }
    }

    func child(_ name: String) throws -> AXUIElement? {
        guard let value = try attribute(name) else { return nil }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { throw InsertionError.noField }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.2)
        return element
    }

    func writable(_ name: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, name as CFString, &settable) == .success
            && settable.boolValue
    }

    func metrics() -> InsertionMetrics {
        let count = try? attribute(kAXNumberOfCharactersAttribute) as? Int
        var range = CFRange()
        guard let value = try? attribute(kAXSelectedTextRangeAttribute),
            CFGetTypeID(value) == AXValueGetTypeID(),
            AXValueGetValue(value as! AXValue, .cfRange, &range),
            range.location >= 0, range.length >= 0, range.location != NSNotFound
        else { return InsertionMetrics(selection: nil, characterCount: count) }
        let selection = NSRange(location: range.location, length: range.length)
        return InsertionMetrics(selection: selection, characterCount: count)
    }
}
