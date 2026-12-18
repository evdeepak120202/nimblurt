import XCTest

@testable import Nimblurt

final class PlaceLastShortcutTests: XCTestCase {
    func testOneInsertionPerDistinctPress() {
        var state = PlaceLastShortcut.PressState()
        XCTAssertTrue(state.shouldFire(down: true))
        XCTAssertFalse(state.shouldFire(down: true))
        XCTAssertFalse(state.shouldFire(down: true))
        XCTAssertFalse(state.shouldFire(down: false))
        XCTAssertTrue(state.shouldFire(down: true))
    }

    func testStrayReleasesCannotTriggerInsertion() {
        var state = PlaceLastShortcut.PressState()
        XCTAssertFalse(state.shouldFire(down: false))
        XCTAssertFalse(state.shouldFire(down: false))
        XCTAssertTrue(state.shouldFire(down: true))
        XCTAssertFalse(state.shouldFire(down: false))
        XCTAssertFalse(state.shouldFire(down: false))
    }
}
