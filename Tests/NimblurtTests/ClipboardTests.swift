import AppKit
import XCTest

@testable import Nimblurt

final class ClipboardTests: XCTestCase {
    @MainActor
    func testRestoresMultipleItemsAndFormatsAfterFailure() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let customType = NSPasteboard.PasteboardType("com.example.test-payload")
        let first = NSPasteboardItem()
        first.setString("original", forType: .string)
        first.setData(Data([42]), forType: customType)
        let second = NSPasteboardItem()
        second.setString("second", forType: .string)
        XCTAssertTrue(board.writeObjects([first, second]))

        do {
            try await TemporaryClipboard.withText("新しい", on: board) {
                XCTAssertEqual(board.string(forType: .string), "新しい")
                throw CancellationError()
            }
            XCTFail("Cancellation should propagate")
        } catch is CancellationError {}

        let items = try XCTUnwrap(board.pasteboardItems)
        XCTAssertEqual(items.map { $0.string(forType: .string) }, ["original", "second"])
        XCTAssertEqual(items.first?.data(forType: customType), Data([42]))
    }

    @MainActor
    func testDoesNotClobberNewerCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("original", forType: .string)
        try await TemporaryClipboard.withText("transcript", on: board) {
            board.clearContents()
            board.setString("new copy", forType: .string)
        }
        XCTAssertEqual(board.string(forType: .string), "new copy")
    }

    @MainActor
    func testRestoresEmptyClipboard() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        try await TemporaryClipboard.withText("temporary", on: board) {
            XCTAssertEqual(board.string(forType: .string), "temporary")
        }
        XCTAssertTrue(try XCTUnwrap(board.pasteboardItems).isEmpty)
    }
}
