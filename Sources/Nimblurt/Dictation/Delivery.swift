import AppKit

/// Reports only observable outcomes. Sending a keyboard event is not proof
/// that the receiving editor accepted the text.
struct Delivery: Equatable {
    let title: String
    let explanation: String?
    let icon: String
    enum Recovery {
        case enableInsertion, offerCopy
    }

    var recovery: Recovery?

    static let saved = Delivery(title: "Ready to copy", explanation: nil, icon: "doc.text")
    static let inserted = Delivery(title: "Inserted at cursor", explanation: nil, icon: "checkmark.circle")
    static let copied = Delivery(title: "Copied · Press ⌘V", explanation: nil, icon: "doc.on.clipboard")

    @MainActor
    static func place(_ text: String, at destination: TextInsertion.Destination, pressReturn: Bool)
        async throws -> Self
    {
        do {
            try await TextInsertion.insert(text, into: destination, pressReturn: pressReturn)
            return .inserted
        } catch let error as InsertionError {
            try Task.checkCancellation()
            // The editor already received a paste request. Leave its clipboard alone.
            if case .windowOnly = error { return failure(error, copied: false) }
            let copied = TextInsertion.recover(text, after: error, version: destination.clipboardVersion)
            return failure(error, copied: copied)
        }
    }

    static func failure(_ error: InsertionError, copied: Bool) -> Self {
        let offerCopy: Recovery? = copied ? nil : .offerCopy
        switch error {
        case .permission:
            return Delivery(
                title: copied ? "Access needed · Paste with ⌘V" : "Insertion needs permission",
                explanation: copied
                    ? "Your text is on the clipboard. Enable insertion to type directly into other apps."
                    : "Copy your text manually or enable insertion to type directly into other apps.",
                icon: "lock", recovery: copied ? .enableInsertion : .offerCopy)
        case .focusChanged:
            return Delivery(
                title: copied ? "Focus changed · ⌘V if needed" : "Focus changed · Check the field",
                explanation: copied
                    ? "The active app or field changed. Return to the original field and paste only if the text is missing."
                    : "The active app or field changed. Check the original field before copying your text.",
                icon: "cursorarrow", recovery: offerCopy)
        case .noField:
            return Delivery(
                title: copied ? "No text field · Click one, then ⌘V" : "No editable field found",
                explanation: copied
                    ? "Your text was copied because the app didn’t expose a text field. Click where you want to paste."
                    : "Copy your text, then click in an editable field and press ⌘V.",
                icon: "character.cursor.ibeam", recovery: offerCopy)
        case .secureInput:
            return Delivery(
                title: "Secure input · Text kept in app",
                explanation: "For privacy, copying and insertion are paused. Leave the secure field first.",
                icon: "lock.shield")
        case .clipboard:
            return Delivery(
                title: "Clipboard unavailable",
                explanation: "The clipboard couldn’t be used safely. Copy the text when you’re ready.",
                icon: "doc.on.clipboard", recovery: offerCopy)
        case .newerCopy:
            return Delivery(
                title: "Kept your newer copy",
                explanation: "You copied something else. Check the field before replacing your clipboard.",
                icon: "doc.on.clipboard", recovery: offerCopy)
        case .windowOnly:
            return Delivery(
                title: "Paste sent · Check the field",
                explanation: "The editor can’t confirm the paste. Check the text before pressing Return.",
                icon: "paperplane")
        case .unconfirmed, .unconfirmedAX:
            return Delivery(
                title: copied ? "Check the field · ⌘V if needed" : "Check the field before retrying",
                explanation: copied
                    ? "The app didn’t confirm the paste. Paste from the clipboard only if the text is missing."
                    : "The app didn’t confirm insertion. Copy and paste only if the text is missing.",
                icon: "questionmark.circle", recovery: offerCopy)
        case .returnFailed:
            return Delivery(
                title: "Inserted · Press Return if needed",
                explanation: "Your text was inserted. Return wasn’t sent, so check the field first.",
                icon: "return")
        }
    }
}
