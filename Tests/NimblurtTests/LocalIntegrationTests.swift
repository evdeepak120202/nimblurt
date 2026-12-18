import Foundation
import Speech
import XCTest

@testable import Nimblurt

/// Opt-in checks for system services that may be absent on CI. No microphone,
/// stored transcripts or third-party accounts are used.
@MainActor
final class LocalIntegrationTests: XCTestCase {
    func testLocalDictation() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NIMBLURT_TEST_APPLE"] == "1")
        guard #available(macOS 26, *), AppleEditor.available, SpeechTranscriber.isAvailable else {
            throw XCTSkip("Enable Apple Intelligence to run this check.")
        }
        let locales = await SpeechTranscriber.installedLocales
        try XCTSkipUnless(
            locales.contains(Locale(identifier: "en_IN")) || locales.contains(Locale(identifier: "en_US")))
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let speech = folder.appending(path: "input.aiff")
        let synth = Process()
        synth.executableURL = URL(filePath: "/usr/bin/say")
        synth.arguments = ["-o", speech.path, "Please send the meeting notes on Friday morning."]
        try synth.run()
        synth.waitUntilExit()
        XCTAssertEqual(synth.terminationStatus, 0)

        let library = Library(files: LocalFiles(directory: folder))
        library.settings.locale = locales.contains(Locale(identifier: "en_IN")) ? "en-IN" : "en-US"
        library.settings.editor = .apple
        let session = DictationSession(library: library)
        let start = Date()
        session.importAudio(speech)
        for _ in 0..<600 where session.isBusy {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(session.isBusy)
        XCTAssertNil(session.message)
        let result = try XCTUnwrap(library.history.first)
        print("Local dictation:", result.raw, "→", result.text, Date().timeIntervalSince(start), "s")
        XCTAssertTrue(result.raw.localizedCaseInsensitiveContains("Friday"))
        XCTAssertTrue(result.text.localizedCaseInsensitiveContains("Friday"))
        XCTAssertGreaterThan(result.duration, 0)
        XCTAssertEqual(session.latest, result)
        XCTAssertEqual(Library(files: LocalFiles(directory: folder)).history, [result])
    }

    func testPrivateOllamaRuntime() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NIMBLURT_TEST_OLLAMA"] == "1")
        let runtime = OllamaService()
        try XCTSkipUnless(runtime.installed, "Install Ollama before running this check.")
        runtime.start()
        defer { runtime.stop() }
        XCTAssertNil(runtime.issue)
        guard runtime.running else { return XCTFail("Could not start managed Ollama") }
        let profile = ProviderKind.ollama.preset()
        for _ in 0..<50 {
            if let names = try? await ProviderClient.models(profile, apiKey: "") {
                print("Discovered \(names.count) cached models")
                return
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTFail("Ollama did not become ready")
    }
}
