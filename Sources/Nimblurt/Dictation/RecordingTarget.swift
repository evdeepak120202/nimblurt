enum RecordingTarget: Equatable {
    case app(String)
    case review, clipboard, secure

    var title: String {
        switch self {
        case .app(let name): name
        case .review: "Review in app"
        case .clipboard: "Clipboard"
        case .secure: "Secure field"
        }
    }

    var symbol: String {
        switch self {
        case .app: "arrow.up.right"
        case .review: "doc.text"
        case .clipboard: "clipboard"
        case .secure: "lock.shield"
        }
    }
}
