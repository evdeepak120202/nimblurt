import Foundation

enum ProviderKind: String, Codable, CaseIterable, Sendable {
    case ollama, llamaCpp, lmStudio, whisperCpp, openAI, groq, compatible

    var title: String {
        switch self {
        case .ollama: "Ollama"
        case .llamaCpp: "llama.cpp"
        case .lmStudio: "LM Studio"
        case .whisperCpp: "whisper.cpp"
        case .openAI: "OpenAI"
        case .groq: "Groq"
        case .compatible: "OpenAI compatible"
        }
    }

    var supportsChat: Bool { self != .whisperCpp }
    var supportsSpeech: Bool { self != .lmStudio && self != .llamaCpp }

    func preset() -> Provider {
        switch self {
        case .ollama:
            Provider(
                name: title, kind: self, baseURL: "http://127.0.0.1:11434",
                model: "qwen3:4b-instruct", speechModel: "gemma4:e2b")
        case .llamaCpp:
            Provider(name: title, kind: self, baseURL: "http://127.0.0.1:8080/v1", model: "local-model")
        case .lmStudio:
            Provider(name: title, kind: self, baseURL: "http://127.0.0.1:1234/v1", model: "")
        case .whisperCpp:
            Provider(name: title, kind: self, baseURL: "http://127.0.0.1:8080", model: "")
        case .openAI:
            Provider(
                name: title, kind: self, baseURL: "https://api.openai.com/v1",
                model: "gpt-5.4-mini", speechModel: "gpt-transcribe")
        case .groq:
            Provider(
                name: title, kind: self, baseURL: "https://api.groq.com/openai/v1",
                model: "llama-3.3-70b-versatile", speechModel: "whisper-large-v3-turbo")
        case .compatible:
            Provider(
                name: title, kind: self, baseURL: "http://127.0.0.1:8000/v1",
                model: "", speechModel: "whisper-1")
        }
    }
}

struct Provider: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var kind: ProviderKind
    var baseURL: String
    var model: String
    var speechModel = ""
    var temperature = 0.1
    var timeout = 90.0
    var contextWindow = 8192

    private static let loopback = ["localhost", "127.0.0.1", "[::1]", "::1"]

    /// Describes the address of the server, not how it processes requests.
    var isLocal: Bool {
        guard let host = try? validatedBaseURL().host()?.lowercased() else { return false }
        return Self.loopback.contains(host)
    }

    func validatedBaseURL() throws -> URL {
        let address = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: address, encodingInvalidCharacters: false),
            let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
            let host = parts.host?.lowercased(), !host.isEmpty,
            parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
            (1...65535).contains(parts.port ?? 1), let url = parts.url
        else {
            throw ProviderError("Enter the server’s base URL without a key, username, query or fragment.")
        }
        guard scheme == "https" || Self.loopback.contains(host) else {
            throw ProviderError(
                "Use HTTPS for remote servers. HTTP is only allowed for localhost, 127.0.0.1 or [::1].")
        }
        return url
    }

    func endpoint(_ path: String) throws -> URL {
        var root = try validatedBaseURL()
        // Ollama's native and OpenAI API paths both start at the server root.
        if kind == .ollama, ["api", "v1"].contains(root.lastPathComponent) {
            root.deleteLastPathComponent()
        }
        if kind == .whisperCpp, root.lastPathComponent == "inference" {
            root.deleteLastPathComponent()
        }
        return root.appendingPathComponent(path)
    }
}

struct ProviderError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
