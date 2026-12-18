import AppKit

@MainActor
enum TemporaryClipboard {
    // Cloning a password can defeat its owner's automatic expiration.
    private static let confidential: Set<NSPasteboard.PasteboardType> = [
        .init("org.nspasteboard.ConcealedType"), .init("com.agilebits.onepassword"),
    ]

    static func canBorrow(_ board: NSPasteboard) -> Bool {
        if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny { return false }
        return confidential.isDisjoint(with: board.types ?? [])
    }

    /// Post one shortcut only. Editors without metrics get extra time to
    /// consume Paste before restoration, but cannot authorize a subsequent Return.
    static func paste(
        _ text: String, on board: NSPasteboard, metrics: () -> InsertionMetrics?,
        validate: () throws -> Void, send: () throws -> Void,
        confirm: (InsertionMetrics) async throws -> Void
    ) async throws {
        try await withText(text, on: board) {
            let revision = board.changeCount
            let before = metrics()
            try validate()
            guard board.changeCount == revision else { throw InsertionError.newerCopy }
            try send()
            let measurable = before?.selection != nil || before?.characterCount != nil
            await Task { try? await Task.sleep(for: .milliseconds(measurable ? 150 : 360)) }.value
            guard board.changeCount == revision else { throw InsertionError.newerCopy }
            guard let before, measurable else { throw InsertionError.windowOnly }
            try await confirm(before)
            guard board.changeCount == revision else { throw InsertionError.newerCopy }
        }
    }

    static func withText(
        _ text: String, on board: NSPasteboard, perform: () async throws -> Void
    ) async throws {
        try Task.checkCancellation()
        let originalCount = board.changeCount
        guard canBorrow(board), let items = board.pasteboardItems,
            items.allSatisfy({ confidential.isDisjoint(with: $0.types) })
        else { throw InsertionError.clipboard }
        let snapshot = try items.map { item in
            let clone = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), clone.setData(data, forType: type) else {
                    throw InsertionError.clipboard
                }
            }
            return clone
        }
        let transcript = NSPasteboardItem()
        transcript.setString(text, forType: .string)
        transcript.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        try Task.checkCancellation()
        guard originalCount == board.changeCount else { throw InsertionError.newerCopy }
        board.prepareForNewContents(with: .currentHostOnly)
        let written = board.writeObjects([transcript])
        let ourCount = board.changeCount
        var keepForManualPaste = false
        defer {
            // Never overwrite something the user copied while the paste was in flight.
            if !keepForManualPaste && ourCount == board.changeCount {
                board.prepareForNewContents(with: .currentHostOnly)
                if !snapshot.isEmpty { board.writeObjects(snapshot) }
            }
        }
        guard written else { throw InsertionError.clipboard }
        do { try await perform() } catch InsertionError.unconfirmed {
            guard ourCount == board.changeCount else { throw InsertionError.newerCopy }
            keepForManualPaste = true
            throw InsertionError.unconfirmed
        }
    }
}
