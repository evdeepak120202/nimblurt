import XCTest

@testable import Nimblurt

final class InsertionTargetTests: XCTestCase {
    func testPasteCountsUTF16UnitsAndRemovesTheOriginalSelection() {
        let before = InsertionMetrics(selection: NSRange(location: 2, length: 1), characterCount: 8)
        let after = InsertionMetrics(selection: NSRange(location: 5, length: 0), characterCount: 10)
        XCTAssertTrue(before.confirms("🎙x", after: after))
        XCTAssertFalse(before.confirms("xy", after: after))
    }

    func testUnchangedLengthAloneDoesNotConfirmReplacement() {
        let before = InsertionMetrics(selection: NSRange(location: 3, length: 4), characterCount: 8)
        let unchangedLength = InsertionMetrics(selection: nil, characterCount: 8)
        let collapsed = InsertionMetrics(selection: NSRange(location: 7, length: 0), characterCount: 8)
        XCTAssertFalse(before.confirms("text", after: unchangedLength))
        XCTAssertTrue(before.confirms("text", after: collapsed))
    }

    func testConflictingOrStaleEvidencePreventsReturn() {
        let before = InsertionMetrics(selection: NSRange(location: 2, length: 0), characterCount: 5)
        let wrongCaret = InsertionMetrics(selection: NSRange(location: 8, length: 0), characterCount: 8)
        let staleCount = InsertionMetrics(selection: NSRange(location: 5, length: 0), characterCount: 5)
        XCTAssertFalse(before.confirms("abc", after: wrongCaret))
        XCTAssertFalse(before.confirms("abc", after: staleCount))
        XCTAssertFalse(before.confirms("abc", after: before))
    }

    func testEditorCanExposeOnlyTheCaretOrOnlyTheCharacterCount() {
        let caret = InsertionMetrics(selection: NSRange(location: 2, length: 0), characterCount: nil)
        let moved = InsertionMetrics(selection: NSRange(location: 4, length: 0), characterCount: nil)
        let count = InsertionMetrics(selection: nil, characterCount: 12)
        let extended = InsertionMetrics(selection: nil, characterCount: 14)
        XCTAssertTrue(caret.confirms("hi", after: moved))
        XCTAssertTrue(count.confirms("hi", after: extended))
        XCTAssertFalse(caret.confirms("hi", after: extended))
        XCTAssertFalse(count.confirms("hi", after: moved))
    }

    func testMissingMetricsAreNeverTreatedAsSuccess() {
        let unknown = InsertionMetrics(selection: nil, characterCount: nil)
        XCTAssertFalse(unknown.confirms("hello", after: unknown))
        XCTAssertFalse(unknown.confirms("", after: unknown))
    }
}
