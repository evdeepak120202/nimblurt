import Foundation

enum ModelRole: String, Identifiable, CaseIterable {
    case speech = "Speech to text"
    case cleanup = "Text cleanup"
    var id: Self { self }
    var icon: String { self == .speech ? "waveform" : "text.badge.checkmark" }

    func modelID(in provider: Provider) -> String {
        self == .speech ? provider.speechModel : provider.model
    }

    func acceptsLocalTag(_ tag: String) -> Bool {
        !tag.isEmpty && (self == .cleanup || LocalModelOption.supportsSpeech(tag))
    }

    func accepts(_ provider: Provider) -> Bool {
        switch self {
        case .speech:
            provider.kind.supportsSpeech && (provider.kind == .whisperCpp || !provider.speechModel.isEmpty)
        case .cleanup: provider.kind.supportsChat && !provider.model.isEmpty
        }
    }
}

extension Preferences {
    func route(_ role: ModelRole) -> Provider? { role == .speech ? speech : cleanup }

    func currentModel(_ role: ModelRole) -> String {
        if let provider = route(role) {
            let id = role.modelID(in: provider)
            return id.isEmpty
                ? provider.name : LocalModelOption.suggested.first(where: { $0.id == id })?.title ?? id
        }
        return role == .speech ? "Apple Speech" : editorName
    }

    mutating func choose(_ role: ModelRole, provider: Provider) {
        guard role.accepts(provider) else { return }
        save(provider)
        switch role {
        case .speech: speechID = provider.id
        case .cleanup: editor = .server(provider.id)
        }
    }

    /// The local library owns one profile. Manually configured profiles at the
    /// same address can have different credentials, models or generation settings.
    private var libraryOllama: Provider? {
        guard let profile = provider(libraryOllamaID), profile.kind == .ollama,
            profile.baseURL == ProviderKind.ollama.preset().baseURL
        else { return nil }
        return profile
    }

    func libraryTag(for role: ModelRole) -> String? {
        guard let local = libraryOllama, route(role)?.id == local.id else { return nil }
        return role.modelID(in: local)
    }

    func savedChoices(for role: ModelRole, installed: [String]) -> [Provider] {
        let managedID = libraryOllama?.id
        return providers.filter { profile in
            guard role.accepts(profile) else { return false }
            let tag = role.modelID(in: profile)
            // Only hide an entry that has its own selectable row in the local library.
            return profile.id != managedID || !role.acceptsLocalTag(tag) || !installed.contains(tag)
        }
    }

    mutating func saveConnection(_ profile: Provider) {
        // Editing a generated connection makes it independent of future library changes.
        if profile.id == libraryOllamaID { libraryOllamaID = nil }
        save(profile)
    }

    mutating func useOllama(_ tag: String, for role: ModelRole) {
        guard role.acceptsLocalTag(tag) else { return }
        let existing = libraryOllama
        var profile = existing ?? ProviderKind.ollama.preset()
        if existing == nil {
            profile.name = "Ollama on this Mac"
            profile.model = ""
            profile.speechModel = ""
        }
        if role == .speech { profile.speechModel = tag } else { profile.model = tag }
        choose(role, provider: profile)
        libraryOllamaID = profile.id
    }

    mutating func preferSystemModels() {
        speechID = nil
        editor = AppleEditor.available ? .apple : .none
        style = .natural
    }
}
