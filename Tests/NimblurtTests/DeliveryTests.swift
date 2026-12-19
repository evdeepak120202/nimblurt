import AppKit
import XCTest

@testable import Nimblurt

@MainActor
final class DeliveryTests: XCTestCase {
    func testPermissionDenialMakesManualPastePossible() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let version = board.changeCount
        XCTAssertTrue(TextInsertion.recover("Hello", after: .permission, version: version, board: board))
        XCTAssertEqual(board.string(forType: .string), "Hello")
        XCTAssertTrue(board.types?.contains(.init("org.nspasteboard.TransientType")) == true)
    }

    func testSecureFieldAndNewCopiesArePreserved() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let version = board.changeCount
        board.clearContents()
        board.setString("New copy", forType: .string)
        XCTAssertFalse(TextInsertion.recover("Hello", after: .focusChanged, version: version, board: board))
        XCTAssertFalse(
            TextInsertion.recover("Hello", after: .secureInput, version: board.changeCount, board: board))
        XCTAssertEqual(board.string(forType: .string), "New copy")
    }

    func testUnconfirmedPasteKeepsTranscriptAvailable() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("Original", forType: .string)
        do {
            try await TemporaryClipboard.withText("Hello", on: board) { throw InsertionError.unconfirmed }
            XCTFail("Unconfirmed paste should reach the caller")
        } catch InsertionError.unconfirmed {}
        XCTAssertEqual(board.string(forType: .string), "Hello")
    }
}

extension DeliveryTests {
    func testUnreadableContentsAreNotReplacedDuringRecovery() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let version = board.changeCount
        for error in [InsertionError.clipboard, .unconfirmedAX, .returnFailed, .newerCopy] {
            XCTAssertFalse(TextInsertion.recover("Example", after: error, version: version, board: board))
        }
        XCTAssertEqual(board.changeCount, version)
    }

    func testRecordingInWindowCopiesWithoutReplacingNewerWork() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let start = board.changeCount
        try TextInsertion.copyLocally("Ready", version: start, board: board)
        XCTAssertEqual(board.string(forType: .string), "Ready")
        XCTAssertThrowsError(try TextInsertion.copyLocally("Stale", version: start, board: board)) {
            XCTAssertEqual($0 as? InsertionError, .newerCopy)
        }
        XCTAssertEqual(board.string(forType: .string), "Ready")
    }
}

extension DeliveryTests {
    func testRecoveryActionsRespectOriginalIntent() async {
        XCTAssertEqual(Delivery.failure(.permission, copied: true).recovery, .enableInsertion)
        XCTAssertEqual(Delivery.failure(.clipboard, copied: false).recovery, .offerCopy)
        XCTAssertEqual(Delivery.failure(.newerCopy, copied: false).recovery, .offerCopy)
        XCTAssertNil(Delivery.failure(.secureInput, copied: false).recovery)
        XCTAssertNil(Delivery.failure(.returnFailed, copied: false).recovery)
        XCTAssertNil(Delivery.failure(.unconfirmed, copied: true).recovery)
        XCTAssertNil(Delivery.saved.recovery)
    }

    func testFallbacksExplainWhyInsertionStopped() async {
        let errors: [InsertionError] = [.permission, .focusChanged, .noField]
        for copied in [true, false] {
            let results = errors.map { Delivery.failure($0, copied: copied) }
            XCTAssertEqual(Set(results.map(\.title)).count, errors.count)
            XCTAssertEqual(Set(results.compactMap(\.explanation)).count, errors.count)
            for result in results {
                XCTAssertNotEqual(result.title, Delivery.copied.title)
                XCTAssertEqual(result.title.contains("⌘V"), copied)
                if !copied { XCTAssertEqual(result.recovery, .offerCopy) }
            }
        }
    }

    func testGuardedPasteDoesNotOfferAnotherPasteOrClaimSuccess() async {
        let result = Delivery.failure(.windowOnly, copied: false)
        XCTAssertEqual(result.title, "Paste sent · Check the field")
        XCTAssertNotEqual(result, .inserted)
        XCTAssertNil(result.recovery)
        XCTAssertFalse(result.explanation?.contains("⌘V") ?? false)
        XCTAssertEqual(result, Delivery.failure(.windowOnly, copied: true))
    }

    func testRecoveryControlsHaveRoomForLongMessages() async {
        let errors: [InsertionError] = [
            .permission, .focusChanged, .noField, .secureInput, .clipboard, .newerCopy,
            .windowOnly, .unconfirmed, .unconfirmedAX, .returnFailed,
        ]
        let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        for error in errors {
            for copied in [true, false] {
                let result = Delivery.failure(error, copied: copied)
                let button: String? =
                    switch result.recovery {
                    case .enableInsertion: PrivacyAction.insertion.title
                    case .offerCopy: "Copy text"
                    case nil: nil
                    }
                let lines = result.title.components(separatedBy: " · ")
                let buttonWidth = button.map { $0.size(withAttributes: [.font: font]).width + 28 } ?? 0
                let available = RecorderLayout.size.width - 31 - 46 - 18 - buttonWidth
                XCTAssertLessThanOrEqual(lines.count, 2)
                for line in lines {
                    let width = line.size(withAttributes: [.font: font]).width
                    XCTAssertLessThanOrEqual(width * 0.91, available * (lines.count == 1 ? 2 : 1), line)
                }
            }
        }
    }
}
