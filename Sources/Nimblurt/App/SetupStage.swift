/// Persist only navigation progress. Permission state always comes from macOS.
enum SetupStage: String, CaseIterable {
    case welcome, microphone, typing, preferences, practice, complete

    static let storageKey = "setupStage"
    static let steps: [Self] = [.microphone, .typing, .preferences, .practice]

    var next: Self {
        switch self {
        case .welcome: .microphone
        case .microphone: .typing
        case .typing: .preferences
        case .preferences: .practice
        case .practice, .complete: .complete
        }
    }

    var previous: Self {
        switch self {
        case .welcome, .microphone: .welcome
        case .typing: .microphone
        case .preferences: .typing
        case .practice: .preferences
        case .complete: .complete
        }
    }
}
