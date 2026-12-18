import AppKit
import XCTest

@testable import Nimblurt

@MainActor
final class NativePasteTests: XCTestCase {
    /// Exercise AppKit's real selection replacement without posting keyboard events,
    /// attaching the editor to a window or accessing the general pasteboard.
    func testMultilinePasteReplacesSelectionAndRestoresPasteboard() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        XCTAssertTrue(board.setString("Previous copy", forType: .string))

        let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 120))
        editor.isRichText = false
        editor.string = "Draft\nReplace this\nEnd"
        editor.setSelectedRange((editor.string as NSString).range(of: "Replace this"))
        let text = "São Paulo → 東京\n🌱"
        let before = InsertionMetrics(
            selection: editor.selectedRange(), characterCount: editor.textStorage?.length)

        try await TemporaryClipboard.withText(text, on: board) {
            XCTAssertTrue(editor.readSelection(from: board, type: .string))
            let after = InsertionMetrics(
                selection: editor.selectedRange(), characterCount: editor.textStorage?.length)
            XCTAssertTrue(before.confirms(text, after: after))
        }
        XCTAssertEqual(editor.string, "Draft\n\(text)\nEnd")
        XCTAssertEqual(board.string(forType: .string), "Previous copy")
    }

    func testConcealedClipboardIsNeverBorrowedOrRecreated() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("Test fixture", forType: .string)
        item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        XCTAssertTrue(board.writeObjects([item]))
        let revision = board.changeCount

        XCTAssertFalse(TemporaryClipboard.canBorrow(board))
        do {
            try await TemporaryClipboard.withText("Transcript", on: board) {
                XCTFail("No paste should be attempted")
            }
            XCTFail("A confidential pasteboard should be left untouched")
        } catch InsertionError.clipboard {}
        XCTAssertEqual(board.changeCount, revision)
    }

    func testNewCopyDuringUnconfirmedPasteTakesPrecedence() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("Original", forType: .string)
        do {
            try await TemporaryClipboard.withText("Transcript", on: board) {
                board.clearContents()
                board.setString("Latest", forType: .string)
                throw InsertionError.unconfirmed
            }
            XCTFail("A newer copy must be reported to the caller")
        } catch InsertionError.newerCopy {}
        XCTAssertEqual(board.string(forType: .string), "Latest")
    }
}
