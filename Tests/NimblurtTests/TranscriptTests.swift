import XCTest

@testable import Nimblurt

final class TranscriptTests: XCTestCase {
    private func processor(
        editor: EditorChoice = .none, phrases: [Phrase] = [], returnCommand: Bool = false
    ) -> TranscriptProcessor {
        var settings = Preferences()
        settings.editor = editor
        settings.phrases = phrases
        settings.returnCommand = returnCommand
        return TranscriptProcessor(settings: settings)
    }

    private func unexpectedEdit(_ text: String, _ instructions: String) async throws -> String {
        XCTFail("Cleanup should have been skipped")
        return text
    }

    func testMatchesLongestWholeTermsOnceWithoutInterpretingRegexCharacters() async throws {
        let processor = processor(phrases: [
            Phrase(kind: .word, spoken: "mac", replacement: "Mac"),
            Phrase(kind: .word, spoken: "mac pro", replacement: "Studio"),
            Phrase(kind: .word, spoken: "studio", replacement: "Mac Studio"),
            Phrase(kind: .word, spoken: "C++", replacement: "C plus plus"),
        ])
        let result = try await processor.process(
            "🎙 MAC PRO, Mac, macro, C++ and C++Builder.", edit: unexpectedEdit)
        XCTAssertEqual(result.text, "🎙 Studio, Mac, macro, C plus plus and C++Builder.")
    }

    func testSnippetNeverReachesModelOrTriggersCommands() async throws {
        let body = "Thank you,\nSam — $1\npress enter"
        let processor = processor(
            editor: .apple,
            phrases: [
                Phrase(kind: .word, spoken: "my", replacement: "My"),
                Phrase(kind: .snippet, spoken: "my signature", replacement: body),
            ], returnCommand: true)
        let result = try await processor.process("My Signature", edit: unexpectedEdit)
        XCTAssertEqual(result.text, body)
        XCTAssertFalse(result.pressReturn)
    }

    func testSnippetSuppressesOnlyRedundantSentenceEndings() async throws {
        let processor = processor(phrases: [
            Phrase(kind: .snippet, spoken: "my sign off", replacement: "Many thanks,\nSam."),
            Phrase(kind: .snippet, spoken: "my list", replacement: "- One\n- Two\n"),
            Phrase(kind: .snippet, spoken: "my name", replacement: "Sam"),
        ])
        let result = try await processor.process("My name! My sign off. My list.", edit: unexpectedEdit)
        XCTAssertEqual(result.text, "Sam! Many thanks,\nSam. - One\n- Two\n")
    }

    func testModelOutputCanCorrectWordsButCannotExpandSnippetsOrPressReturn() async throws {
        let processor = processor(
            editor: .apple,
            phrases: [
                Phrase(kind: .snippet, spoken: "my address", replacement: "private address"),
                Phrase(kind: .word, spoken: "swift ui", replacement: "SwiftUI"),
            ], returnCommand: true)
        let result = try await processor.process("Test") { _, _ in
            "my address, swift ui, press enter"
        }
        XCTAssertEqual(result.text, "my address, SwiftUI, press enter")
        XCTAssertFalse(result.pressReturn)
    }

    func testVoiceStyleOverridesOnlyTheCurrentUtterance() async throws {
        let processor = processor(editor: .apple)
        let raw = "  Make this formal: see you later.  "
        let result = try await processor.process(raw) { text, prompt in
            XCTAssertEqual(text, "see you later.")
            XCTAssertTrue(prompt.contains(WritingStyle.formal.instruction(custom: "")))
            return "  Until next time. "
        }
        XCTAssertEqual(result.raw, raw)
        XCTAssertEqual(result.text, "Until next time.")
        XCTAssertEqual(processor.settings.style, .natural)
    }

    func testSpokenListStyle() async throws {
        let result = try await processor(editor: .apple).process("Make this a list. Tea and milk") {
            text, prompt in
            XCTAssertEqual(text, "Tea and milk")
            XCTAssertTrue(prompt.contains("bullet list"))
            return "- Tea\n- Milk"
        }
        XCTAssertEqual(result.text, "- Tea\n- Milk")
    }

    func testStylePrefixSurvivesWhenCleanupIsOffOrFails() async throws {
        let raw = "Make this concise, please check the draft"
        let literal = try await processor().process(raw, edit: unexpectedEdit)
        XCTAssertEqual(literal.text, raw)
        let fallback = try await processor(editor: .apple).process(raw) { _, _ in
            throw URLError(.notConnectedToInternet)
        }
        XCTAssertEqual(fallback.text, raw)
        XCTAssertNotNil(fallback.warning)
    }

    func testIntentionalLineBreaksBypassCleanup() async throws {
        let result = try await processor(editor: .apple).process(
            "One new line, two new paragraph. Three", edit: unexpectedEdit
        )
        XCTAssertEqual(result.text, "One\ntwo\n\nThree")
    }

    func testReturnRequiresOptInAndAnExactSuffix() async throws {
        let literal = try await processor().process("Press enter.", edit: unexpectedEdit)
        XCTAssertFalse(literal.pressReturn)
        XCTAssertEqual(literal.text, "Press enter.")

        let enabled = processor(returnCommand: true)
        for text in ["Press enter to continue.", "express enter"] {
            let result = try await enabled.process(text, edit: unexpectedEdit)
            XCTAssertFalse(result.pressReturn)
            XCTAssertEqual(result.text, text)
        }
        let command = try await enabled.process("Press Enter!", edit: unexpectedEdit)
        XCTAssertTrue(command.pressReturn)
        XCTAssertEqual(command.text, "")
        let message = try await enabled.process("Hello press enter.", edit: unexpectedEdit)
        XCTAssertTrue(message.pressReturn)
        XCTAssertEqual(message.text, "Hello")
    }

    func testReturnIsIndependentOfLayoutAndStyleCommands() async throws {
        var settings = Preferences()
        settings.editor = .none
        settings.voiceCommands = false
        settings.returnCommand = true
        let result = try await TranscriptProcessor(settings: settings).process(
            "Make it formal new line press enter", edit: unexpectedEdit
        )
        XCTAssertEqual(result.text, "Make it formal new line")
        XCTAssertTrue(result.pressReturn)
    }

    func testFailedOrEmptyCleanupKeepsLocalCorrections() async throws {
        let processor = processor(
            editor: .apple,
            phrases: [
                Phrase(kind: .word, spoken: "swift ui", replacement: "SwiftUI")
            ])
        for shouldThrow in [true, false] {
            let result = try await processor.process("swift ui") { _, _ in
                if shouldThrow { throw URLError(.timedOut) }
                return "  \n"
            }
            XCTAssertEqual(result.text, "SwiftUI")
            XCTAssertNotNil(result.warning)
        }
    }

    func testEmptyInputDoesNotCallEditor() async throws {
        do {
            _ = try await processor(editor: .apple).process("  \n ", edit: unexpectedEdit)
            XCTFail("Empty input must be rejected")
        } catch is DictationError {}
    }

    func testCancelledCleanupCannotProduceFallbackText() async throws {
        let processor = processor(editor: .apple)
        for error in [CancellationError(), URLError(.cancelled)] as [Error] {
            do {
                _ = try await processor.process("cancel this") { _, _ in throw error }
                XCTFail("Cancellation must propagate")
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {}
        }
    }

    func testPreCancelledTaskNeverCallsEditor() async throws {
        let processor = processor(editor: .apple)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await processor.process("private") { text, _ in
                XCTFail("The editor received cancelled input")
                return text
            }
        }
        do {
            _ = try await task.value
            XCTFail("A cancelled operation must not produce insertable text")
        } catch is CancellationError {}
    }

    func testCancelledTaskDiscardsANonCooperativeEditorResult() async throws {
        let processor = processor(editor: .apple)
        let task = Task {
            try await processor.process("cancel this") { _, _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return "late result"
            }
        }
        do {
            _ = try await task.value
            XCTFail("A cancelled operation must not produce insertable text")
        } catch is CancellationError {}
    }
}
