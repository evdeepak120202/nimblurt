import Foundation

struct DictationEngine {
    let settings: Preferences

    @MainActor
    func transcribe(_ file: URL) async throws -> String {
        // Only dictionary entries are speech hints. Snippet content is private.
        let words = settings.phrases.filter { $0.kind == .word }.map(\.replacement)
        if settings.speechID == nil {
            return try await SpeechCapture.transcribe(file: file, locale: settings.locale, hints: words)
        }
        guard let provider = settings.speech else { throw DictationError("Choose a speech provider.") }
        return try await ProviderClient.transcribe(
            provider, file: file, locale: settings.locale, hints: words)
    }

    func process(_ raw: String) async throws -> Transcript {
        try await TranscriptProcessor(settings: settings).process(raw) { text, instructions in
            switch settings.editor {
            case .none: return text
            case .apple: return try await AppleEditor.edit(text, instructions: instructions)
            case .server:
                guard let provider = settings.cleanup else { throw DictationError("Choose a cleanup model.") }
                return try await ProviderClient.complete(provider, system: instructions, text: text)
            }
        }
    }
}
