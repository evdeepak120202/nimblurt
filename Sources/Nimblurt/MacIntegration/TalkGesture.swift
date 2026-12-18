import Foundation

/// Short taps leave the recording open briefly so a second tap can lock it.
/// Longer presses finish immediately on release.
struct TalkGesture {
    enum Action: Equatable {
        case start, waitForSecondTap, lock, finish
    }

    private enum State {
        case idle, holding, waiting, locked
    }

    private let toggle: Bool
    private var state = State.idle
    private var pressedAt: TimeInterval?

    init(toggle: Bool) {
        self.toggle = toggle
    }

    mutating func press(at time: TimeInterval) -> Action? {
        guard pressedAt == nil else { return nil }  // Ignore keyboard auto-repeat.
        pressedAt = time
        switch state {
        case .idle:
            state = toggle ? .locked : .holding
            return .start
        case .waiting:
            state = .locked
            return .lock
        case .locked:
            state = .idle
            return .finish
        case .holding:
            return nil
        }
    }

    mutating func release(at time: TimeInterval) -> Action? {
        defer { pressedAt = nil }
        guard let pressedAt, state == .holding else { return nil }
        if time - pressedAt < 0.25 {
            state = .waiting
            return .waitForSecondTap
        }
        state = .idle
        return .finish
    }

    mutating func expire() -> Action? {
        guard state == .waiting else { return nil }
        state = .idle
        return .finish
    }

    mutating func reset() {
        // Ignore repeats until the matching release if the UI stopped a hold.
        state = .idle
    }
}
