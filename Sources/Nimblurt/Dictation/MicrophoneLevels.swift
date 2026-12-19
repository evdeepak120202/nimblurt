import Foundation

/// A short envelope of amplitudes, with one sample per meter update. Silence
/// advances the window too, so a pause never leaves stale peaks on screen.
struct MicrophoneLevels {
    static let count = 29
    private(set) var samples = Array(repeating: Float.zero, count: count)
    var current: Float { samples.last ?? 0 }

    mutating func append(_ value: Float) {
        samples.removeFirst()
        samples.append(value.isFinite ? min(max(value, 0), 1) : 0)
    }
}
