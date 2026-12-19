import AppKit
import XCTest

@testable import Nimblurt

@MainActor
final class MenuStatusTests: XCTestCase {
    func testActiveWorkTakesPriorityOverWarningsAndUpdates() {
        XCTAssertEqual(MenuStatus(phase: .recording, shortcutError: true, version: "2"), .recording)
        for phase in [DictationSession.Phase.starting, .transcribing, .editing, .importing, .delivering] {
            XCTAssertEqual(
                MenuStatus(phase: phase, shortcutError: true, version: "2"), .working(phase.rawValue))
        }
        XCTAssertEqual(MenuStatus(phase: .idle, shortcutError: true, version: "2"), .conflict)
        XCTAssertEqual(MenuStatus(phase: .idle, shortcutError: false, version: "2"), .update("2"))
        XCTAssertEqual(MenuStatus(phase: .idle, shortcutError: false, version: nil), .ready)
    }

    func testStatusItemsHaveDistinctTemplatesAndLabelsWithoutChangingWidth() throws {
        let statuses: [MenuStatus] = [.ready, .recording, .working("Processing"), .conflict, .update("2")]
        var representations = Set<Data>()
        for status in statuses {
            let image = status.image
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size, MenuStatus.ready.image.size)
            representations.insert(try XCTUnwrap(image.tiffRepresentation))
        }
        XCTAssertEqual(representations.count, statuses.count)
        XCTAssertEqual(Set(statuses.map(\.label)).count, statuses.count)
        for symbol in ["text.cursor", "text.line.first.and.arrowtriangle.forward", "macwindow", "power"] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }
}
