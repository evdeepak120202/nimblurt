import XCTest

@testable import Nimblurt

final class HotKeyTests: XCTestCase {
    func testHoldIgnoresRepeatAndEndsOnRelease() {
        var gesture = TalkGesture(toggle: false)
        XCTAssertEqual(gesture.press(at: 0), .start)
        XCTAssertNil(gesture.press(at: 0.8))
        XCTAssertEqual(gesture.release(at: 0.9), .finish)
        XCTAssertNil(gesture.release(at: 1))
        XCTAssertNil(gesture.expire())
    }

    func testDoubleTapLocksUntilNextPress() {
        var gesture = TalkGesture(toggle: false)
        XCTAssertEqual(gesture.press(at: 0), .start)
        XCTAssertEqual(gesture.release(at: 0.1), .waitForSecondTap)
        XCTAssertEqual(gesture.press(at: 0.2), .lock)
        XCTAssertNil(gesture.release(at: 0.3))
        XCTAssertNil(gesture.expire())
        XCTAssertEqual(gesture.press(at: 5), .finish)
        XCTAssertNil(gesture.release(at: 5.2))
    }

    func testSingleTapExpiresOnlyOnce() {
        var gesture = TalkGesture(toggle: false)
        XCTAssertEqual(gesture.press(at: 0), .start)
        XCTAssertEqual(gesture.release(at: 0.1), .waitForSecondTap)
        XCTAssertEqual(gesture.expire(), .finish)
        XCTAssertNil(gesture.expire())
        XCTAssertEqual(gesture.press(at: 1), .start)
    }

    func testToggleOnlyRespondsToDistinctPresses() {
        var gesture = TalkGesture(toggle: true)
        XCTAssertEqual(gesture.press(at: 0), .start)
        XCTAssertNil(gesture.press(at: 0.4))
        XCTAssertNil(gesture.release(at: 1))
        XCTAssertEqual(gesture.press(at: 1.5), .finish)
        XCTAssertNil(gesture.press(at: 2))
        XCTAssertNil(gesture.release(at: 2.1))
        XCTAssertEqual(gesture.press(at: 3), .start)
    }

    func testManualStopIgnoresHeldKeyAndPendingTap() {
        var gesture = TalkGesture(toggle: false)
        XCTAssertEqual(gesture.press(at: 0), .start)
        gesture.reset()
        XCTAssertNil(gesture.press(at: 1))
        XCTAssertNil(gesture.release(at: 1.1))
        XCTAssertEqual(gesture.press(at: 2), .start)
        XCTAssertEqual(gesture.release(at: 2.1), .waitForSecondTap)
        gesture.reset()
        XCTAssertNil(gesture.expire())
        XCTAssertEqual(gesture.press(at: 2.2), .start)
    }
}
