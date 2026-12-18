import Foundation
import FoundationModels

enum AppleEditor {
    static var available: Bool {
        if #available(macOS 26, *) {
            return SystemLanguageModel.default.isAvailable
        }
        return false
    }

    static func edit(_ text: String, instructions: String) async throws -> String {
        guard #available(macOS 26, *), available else {
            throw DictationError(
                "Apple Intelligence is unavailable. Check System Settings or choose another cleanup model.")
        }
        let session = LanguageModelSession(instructions: instructions)
        return try await session.respond(to: text, options: .init(temperature: 0)).content
    }
}
