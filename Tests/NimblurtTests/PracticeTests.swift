import Foundation
import Speech
import XCTest

@testable import Nimblurt

@MainActor
final class PracticeTests: XCTestCase {
    func testOnlyDeviceLanguageAndExplicitAppleCleanupCarryIntoPractice() {
        var settings = Preferences()
        let server = ProviderKind.groq.preset()
        settings.deviceID = "example-mic"
        settings.locale = "fr-CA"
        settings.providers = [server]
        settings.speechID = server.id
        settings.editor = .server(server.id)
        settings.customInstruction = "Private prompt"
        settings.phrases = [Phrase(kind: .snippet, spoken: "example", replacement: "Private text")]
        settings.output = .copy
        settings.returnCommand = true
        let isolated = DictationSession.practiceSettings(from: settings)
        XCTAssertEqual(isolated.deviceID, settings.deviceID)
        XCTAssertEqual(isolated.locale, settings.locale)
        XCTAssertNil(isolated.speechID)
        XCTAssertEqual(isolated.editor, .none)
        XCTAssertTrue(isolated.providers.isEmpty)
        XCTAssertTrue(isolated.phrases.isEmpty)
        XCTAssertTrue(isolated.customInstruction.isEmpty)
        XCTAssertEqual(isolated.output, .review)
        XCTAssertFalse(isolated.returnCommand)
        XCTAssertFalse(isolated.keepHistory)
        settings.editor = .apple
        XCTAssertEqual(
            DictationSession.practiceSettings(from: settings).editor, AppleEditor.available ? .apple : .none)
        settings.editor = .none
        XCTAssertEqual(DictationSession.practiceSettings(from: settings).editor, .none)
    }

    func testFailedExerciseIsPrivateAndCanBeDismissed() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = Library(files: LocalFiles(directory: folder))
        let saved = Entry(text: "Earlier entry", raw: "Earlier entry", source: "Example", duration: 1)
        library.record(saved)
        let session = DictationSession(library: library)
        session.message = "Previous status"
        session.importPractice(folder.appending(path: "missing.wav"))
        try await waitForIdle(session)
        XCTAssertTrue(session.practicing)
        XCTAssertNotNil(session.practiceError)
        XCTAssertNil(session.practiceText)
        XCTAssertNil(session.latest)
        XCTAssertNil(session.delivery)
        XCTAssertEqual(session.message, "Previous status")
        XCTAssertEqual(library.history, [saved])
        session.endPractice()
        XCTAssertFalse(session.practicing)
        XCTAssertNil(session.practiceError)
    }

    func testLeavingWhileImportIsPendingDiscardsLateErrors() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = DictationSession(library: Library(files: LocalFiles(directory: folder)))
        session.importPractice(folder.appending(path: "absent.aiff"))
        XCTAssertEqual(session.phase, .importing)
        session.endPractice()
        await Task.yield()
        XCTAssertFalse(session.practicing)
        XCTAssertFalse(session.isBusy)
        XCTAssertNil(session.message)
        XCTAssertNil(session.practiceText)
        XCTAssertNil(session.practiceError)
    }

    /// Optional end-to-end exercise with installed models and synthetic audio.
    /// No hardware capture, shortcut registration or user data is required.
    func testPracticeWithInstalledEnglishModel() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NIMBLURT_TEST_APPLE"] == "1")
        guard #available(macOS 26, *), SpeechTranscriber.isAvailable,
            let locale = await SpeechTranscriber.installedLocales.first(where: {
                $0.language.languageCode?.identifier == "en"
            })
        else { throw XCTSkip("An installed English transcription model is required.") }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let input = folder.appending(path: "practice.aiff")
        let synth = Process()
        synth.executableURL = URL(filePath: "/usr/bin/say")
        synth.arguments = ["-o", input.path, "Please share the meeting notes on Friday morning."]
        try synth.run()
        synth.waitUntilExit()
        XCTAssertEqual(synth.terminationStatus, 0)
        let library = Library(files: LocalFiles(directory: folder))
        library.settings.locale = locale.identifier
        library.settings.editor = .none
        library.settings.phrases = [Phrase(kind: .snippet, spoken: "Friday", replacement: "Hidden snippet")]
        let session = DictationSession(library: library)
        session.message = "Previous status"
        session.importPractice(input)
        try await waitForIdle(session)
        XCTAssertNil(session.practiceError)
        let text = try XCTUnwrap(session.practiceText)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("Friday"))
        XCTAssertFalse(text.contains("Hidden snippet"))
        XCTAssertTrue(library.history.isEmpty)
        XCTAssertTrue(Library(files: LocalFiles(directory: folder)).history.isEmpty)
        XCTAssertEqual(session.message, "Previous status")
        XCTAssertNil(session.delivery)
        XCTAssertNil(session.latest)
        session.endPractice()
        XCTAssertNil(session.practiceText)
    }

    private func waitForIdle(_ session: DictationSession) async throws {
        for _ in 0..<300 where session.isBusy {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(session.isBusy)
    }
}
