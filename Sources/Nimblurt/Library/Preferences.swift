import Foundation

enum WritingStyle: String, Codable, CaseIterable {
    case natural = "Natural"
    case formal = "Formal"
    case concise = "Concise"
    case list = "Bullet list"
    case custom = "Custom"

    func instruction(custom: String) -> String {
        switch self {
        case .natural: "Keep the speaker’s wording and tone."
        case .formal: "Use a professional tone and complete sentences."
        case .concise: "Tighten the wording without omitting facts."
        case .list: "Format the items as a plain-text bullet list, one item per line."
        case .custom: custom
        }
    }
}

enum EditorChoice: Codable, Equatable, Hashable {
    case none
    case apple
    case server(UUID)
}

struct Preferences: Codable, Equatable {
    var talkKey = TalkKey.standard
    var toggle = false
    var insertAutomatically = true
    var deviceID = ""
    var locale = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
    var keepHistory = true
    var voiceCommands = true
    var returnCommand = false
    var style = WritingStyle.natural
    var customInstruction = ""
    var speechID: UUID?
    var editor: EditorChoice = AppleEditor.available ? .apple : .none
    var providers: [Provider] = []

    // Optional keys let older settings retain their previous meaning on upgrade.
    var libraryOllamaID: UUID?
    var protectDetails: Bool?
    var placeLastEnabled: Bool?
    var copyOnly: Bool?
    var appRules: [AppRule]?

    var protectsDetails: Bool {
        get { protectDetails ?? true }
        set { protectDetails = newValue }
    }

    var canPlaceLast: Bool {
        get { placeLastEnabled ?? true }
        set { placeLastEnabled = newValue }
    }

    var output: OutputMode {
        get { insertAutomatically ? .insert : (copyOnly == true ? .copy : .review) }
        set {
            insertAutomatically = newValue == .insert
            copyOnly = newValue == .copy
        }
    }
    var phrases: [Phrase] = []

    func provider(_ id: UUID?) -> Provider? {
        providers.first { $0.id == id }
    }

    var speech: Provider? { provider(speechID) }

    var cleanup: Provider? {
        guard case .server(let id) = editor else { return nil }
        return provider(id)
    }

    var editorName: String {
        switch editor {
        case .none: "Off"
        case .apple: "Apple Intelligence"
        case .server: cleanup?.name ?? "Unavailable"
        }
    }

    var routing: String {
        let routes = [speech, cleanup].compactMap { $0 }
        if routes.isEmpty { return "On this Mac" }
        if routes.allSatisfy(\.isLocal) { return "Local server" }
        return "Remote server"
    }

    mutating func save(_ profile: Provider) {
        if editor == .server(profile.id) && (!profile.kind.supportsChat || profile.model.isEmpty) {
            editor = .none
        }
        let speechReady = profile.kind == .whisperCpp || !profile.speechModel.isEmpty
        if speechID == profile.id && (!profile.kind.supportsSpeech || !speechReady) {
            speechID = nil
        }
        if let index = providers.firstIndex(where: { $0.id == profile.id }) {
            providers[index] = profile
        } else {
            providers.append(profile)
        }
    }

    mutating func removeProvider(id: UUID) {
        if libraryOllamaID == id { libraryOllamaID = nil }
        if speechID == id { speechID = nil }
        if editor == .server(id) { editor = .none }
        providers.removeAll { $0.id == id }
    }
}

struct Phrase: Identifiable, Equatable, Codable {
    enum Kind: String, Codable { case word, snippet }
    var id = UUID()
    var kind: Kind
    var spoken: String
    var replacement: String
}
