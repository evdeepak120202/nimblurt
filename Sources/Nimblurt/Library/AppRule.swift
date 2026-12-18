import Foundation

enum OutputMode: String, CaseIterable, Codable {
    case insert = "Insert at cursor"
    case copy = "Copy to clipboard"
    case review = "Review in app"
}

enum PasteMode: String, Codable, CaseIterable {
    case automatic = "Automatic"
    case field = "Require an editable field"
    case window = "Allow window-level paste"

    func allowsWindow(for bundleID: String?) -> Bool {
        switch self {
        case .automatic: bundleID == "com.openai.codex"
        case .field: false
        case .window: true
        }
    }
}

/// Per-app privacy rules can narrow the current processing route. They never
/// introduce a new remote provider.
struct AppRule: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    var style: WritingStyle?
    var output: OutputMode?
    var useOnDeviceOnly = false
    var skipCleanup = false
    var skipHistory = false
    var pasteMode: PasteMode?

    var id: String { bundleID }
}

extension Preferences {
    func pasteMode(for bundleID: String?) -> PasteMode {
        appRules?.first { $0.bundleID == bundleID }?.pasteMode ?? .automatic
    }

    /// Some menu-bar helpers and command-line apps have no bundle identifier.
    /// A missing identifier must never bypass a per-app privacy restriction.
    func forShortcut(_ bundleID: String?) -> Self {
        guard bundleID == nil, let rules = appRules, !rules.isEmpty else {
            return forApplication(bundleID)
        }
        let outputs = rules.compactMap(\.output)
        let safest: OutputMode? =
            outputs.contains(.review) || output == .review
            ? .review : outputs.contains(.copy) ? .copy : nil
        return applying(
            AppRule(
                bundleID: "", name: "",
                output: safest,
                useOnDeviceOnly: rules.contains(where: \.useOnDeviceOnly),
                skipCleanup: rules.contains(where: \.skipCleanup),
                skipHistory: rules.contains(where: \.skipHistory)))
    }

    func forApplication(_ bundleID: String?) -> Self {
        guard let bundleID, let rule = appRules?.first(where: { $0.bundleID == bundleID }) else {
            return self
        }
        return applying(rule)
    }

    private func applying(_ rule: AppRule) -> Self {
        var result = self
        if let style = rule.style { result.style = style }
        if let output = rule.output { result.output = output }
        if rule.useOnDeviceOnly {
            result.speechID = nil
            result.editor = editor != .none && AppleEditor.available ? .apple : .none
        }
        if rule.skipCleanup { result.editor = .none }
        if rule.skipHistory { result.keepHistory = false }
        return result
    }
}
