import AppKit
@preconcurrency import ApplicationServices

/// Native text controls and rich editors need different levels of verification.
/// An app exposing only its editor surface can accept Paste but never Return.
enum PasteFocus<Node: Equatable>: Equatable {
    case editor(Node)
    case surface(Node)
    case window

    var editor: Node? {
        if case .editor(let node) = self { return node }
        return nil
    }

    /// Never downgrade a captured field to a window when it disappears.
    func validate(against current: Self) throws(InsertionError) {
        guard self == current else { throw .focusChanged }
    }
}

struct EditorTraits {
    var role: String
    var secure = false
    var enabled = true
    var editable = false
    var hasCaret = false

    enum Kind: Equatable { case editor, container, reject }

    func classify() throws(InsertionError) -> Kind {
        guard !secure else { throw .secureInput }
        guard enabled else { throw .noField }
        switch role {
        case kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole, "AXSearchField":
            return .editor
        case kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXMenuItemRole, kAXPopUpButtonRole,
            kAXSliderRole, "AXLink", kAXImageRole, kAXRowRole, kAXTableRole:
            return .reject
        case kAXStaticTextRole:
            return editable ? .editor : .reject
        default:
            if editable || hasCaret { return .editor }
            switch role {
            case kAXGroupRole, kAXScrollAreaRole, kAXUnknownRole, "AXWebArea", "AXDocument",
                "AXText", "AXLayoutArea", "AXHTMLContent", kAXWindowRole, kAXApplicationRole:
                return .container
            default: return .reject
            }
        }
    }
}

enum PasteWindow: Equatable {
    case element(AXUIElement)
    case number(CGWindowID)

    /// Some cross-platform apps publish a window to the compositor before
    /// exposing it to Accessibility. Ignore panels and all window contents.
    static func frontNumber(for pid: pid_t) -> CGWindowID? {
        let windows =
            CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID) as? [[String: Any]]
        let front = windows?.first {
            ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
        }
        return front?[kCGWindowNumber as String] as? CGWindowID
    }
}

extension AXUIElement {
    func focusedWindow(pid: pid_t) throws -> PasteWindow {
        if let window = try child(kAXFocusedWindowAttribute) { return .element(window) }
        if let number = PasteWindow.frontNumber(for: pid) { return .number(number) }
        throw InsertionError.noField
    }

    /// AppKit, WebKit and Chromium can report different nodes for the same
    /// editor. Prefer an explicit editable ancestor over a transient text run.
    func pasteFocus(pid: pid_t, mode: PasteMode, allowsOpaqueWindow: Bool) throws -> PasteFocus<AXUIElement> {
        var focused = try child(kAXFocusedUIElementAttribute)
        if focused == nil {
            let system = AXUIElementCreateSystemWide()
            AXUIElementSetMessagingTimeout(system, 0.15)
            if let candidate = try system.child(kAXFocusedUIElementAttribute) {
                var owner: pid_t = 0
                if AXUIElementGetPid(candidate, &owner) == .success, owner == pid { focused = candidate }
            }
        }
        guard let focused else {
            guard mode != .field, allowsOpaqueWindow || hasPasteCommand() else {
                throw InsertionError.noField
            }
            return .window
        }

        var node = focused
        var initialKind: EditorTraits.Kind?
        for depth in 0..<6 {
            let role = try node.attribute(kAXRoleAttribute) as? String ?? kAXUnknownRole
            let secure =
                try node.attribute(kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
                || node.attribute("AXProtectedContent") as? Bool == true
            let enabled = try node.attribute(kAXEnabledAttribute) as? Bool != false
            var traits = EditorTraits(role: role, secure: secure, enabled: enabled)
            let baseKind = try traits.classify()
            if baseKind == .editor { return .editor(node) }
            if depth == 0, baseKind == .reject && role != kAXStaticTextRole {
                throw InsertionError.noField
            }
            if depth == 0, let owner = try node.child("AXEditableAncestor"), owner != node {
                initialKind = baseKind
                node = owner
                continue
            }
            if role == kAXWindowRole || role == kAXApplicationRole {
                if depth == 0 { initialKind = baseKind }
                break
            }
            traits.editable =
                try node.attribute("AXEditable") as? Bool == true || node.writable(kAXSelectedTextAttribute)
            if baseKind == .container {
                traits.hasCaret =
                    node.metrics().selection != nil || node.writable(kAXSelectedTextRangeAttribute)
            }
            let kind = try traits.classify()
            if kind == .editor { return .editor(node) }
            if depth == 0 { initialKind = kind }
            guard let parent = try node.child(kAXParentAttribute), parent != node else { break }
            node = parent
        }

        guard mode != .field else { throw InsertionError.noField }
        // A focused web view or custom text group may have no AX selection,
        // even though keyboard paste works. Do not use the whole application
        // as evidence of an editor without a narrower compatibility signal.
        let role = try focused.attribute(kAXRoleAttribute) as? String
        if role == kAXApplicationRole || role == kAXWindowRole {
            guard allowsOpaqueWindow || hasPasteCommand() else { throw InsertionError.noField }
            return .window
        }
        guard initialKind == .container || (role == kAXStaticTextRole && allowsOpaqueWindow)
        else { throw InsertionError.noField }
        return .surface(focused)
    }

    /// Resolve the standard Paste shortcut without reading localized labels,
    /// menu contents such as recent documents, or the destination's value.
    private func hasPasteCommand() -> Bool {
        guard let bar = try? child(kAXMenuBarAttribute) else { return false }
        for item in bar.children.prefix(12) {
            guard let menu = item.children.first else { continue }
            for command in menu.children.prefix(48) {
                guard let key = try? command.attribute(kAXMenuItemCmdCharAttribute) as? String,
                    key.lowercased() == "v",
                    (try? command.attribute(kAXMenuItemCmdModifiersAttribute) as? Int) == 0,
                    (try? command.attribute(kAXEnabledAttribute) as? Bool) == true
                else { continue }
                return true
            }
        }
        return false
    }

    private var children: [AXUIElement] {
        (try? attribute(kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }
}
