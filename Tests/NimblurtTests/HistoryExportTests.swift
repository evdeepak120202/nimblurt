import Foundation
import XCTest

@testable import Nimblurt

final class HistoryExportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testHistoryFiltersAndExportsMatchVisibleVersions() {
        let changed = Entry(
            date: now, text: "Meet on Friday.", raw: "Meet Thursday actually Friday.",
            source: "Local", duration: 10)
        let old = Entry(
            date: now.addingTimeInterval(-7 * 86_400), text: "Hidden.", raw: "Hidden.",
            source: "Local", duration: 4)
        let second = Entry(
            date: now.addingTimeInterval(-86_400), text: "Follow up", raw: "Follow up",
            source: "Other", duration: 12)
        let items = [old, second, changed]
        let week = HistoryExport(items, period: .week, now: now)
        XCTAssertEqual(week.entries, [changed, second])
        XCTAssertEqual(week.days.count, 2)
        XCTAssertEqual(week.days.first?.entries, [changed])
        XCTAssertEqual(week.duration, 22)
        XCTAssertEqual(week.wordCount, 5)
        XCTAssertFalse(String(decoding: week.data(.plain), as: UTF8.self).contains("Thursday"))
        let filtered = HistoryExport(items, query: "THURSDAY", source: "Local", originals: [changed.id])
        XCTAssertEqual(filtered.entries, [changed])
        XCTAssertEqual(filtered.wordCount, 4)
        for format in [HistoryExport.Format.plain, .markdown] {
            let output = String(decoding: filtered.data(format), as: UTF8.self)
            XCTAssertTrue(output.contains(changed.raw))
            XCTAssertFalse(output.contains(changed.text))
            XCTAssertFalse(output.contains(second.text))
        }
        XCTAssertEqual(HistoryExport(items, source: "Other").entries, [second])
    }

    func testMarkdownKeepsSpokenMarkupLiteral() {
        let entry = Entry(text: "# Heading\r\n<script>", raw: "Different", source: "Local", duration: 3601)
        let markdown = String(decoding: HistoryExport([entry]).data(.markdown), as: UTF8.self)
        XCTAssertTrue(markdown.contains("    # Heading\n    <script>"))
        XCTAssertFalse(markdown.contains("Different"))
    }

    func testSnippetRoundTripPreservesExactContentsAndRefreshesIDs() throws {
        let item = Phrase(kind: .snippet, spoken: "my closing", replacement: " Thanks!\n\n")
        let data = try PhraseTransfer.encode([item])
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains(item.id.uuidString))
        let result = try PhraseTransfer.decode(data, as: .snippet, existing: [])
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.items.first?.replacement, item.replacement)
        XCTAssertNotEqual(result.items.first?.id, item.id)
    }

    func testImportSkipsCaseWhitespaceAndCrossKindDuplicates() throws {
        let data = Data(
            """
            [
                {"spoken": "  MY  CLOSING", "replacement": "wrong"},
                {"spoken": " swift   you eye ", "replacement": " SwiftUI "},
                {"spoken": "Swift You Eye", "replacement": "wrong"},
                {"spoken": "", "replacement": "empty trigger"},
                {"spoken": "empty value", "replacement": "   "},
                {"kind": "snippet", "spoken": "new", "replacement": "wrong kind"}
            ]
            """.utf8)
        let existing = Phrase(kind: .snippet, spoken: "my closing", replacement: "Thanks")
        let result = try PhraseTransfer.decode(data, as: .word, existing: [existing])
        XCTAssertEqual(result.duplicates, 2)
        XCTAssertEqual(result.invalid, 3)
        XCTAssertEqual(result.items.map(\.spoken), ["swift you eye"])
        XCTAssertEqual(result.items.map(\.replacement), ["SwiftUI"])
        XCTAssertThrowsError(try PhraseTransfer.decode(Data("{}".utf8), as: .word, existing: []))
    }
}
