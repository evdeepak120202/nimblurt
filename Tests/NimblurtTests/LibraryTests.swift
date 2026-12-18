import XCTest

@testable import Nimblurt

final class LibraryTests: XCTestCase {
    private func temporaryFiles() -> LocalFiles {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
        return LocalFiles(directory: directory)
    }

    private func entry(_ text: String) -> Entry {
        Entry(text: text, raw: text, source: "Local", duration: 1.5)
    }

    @MainActor
    func testHistoryBoundsNewestFirstAndPersistsDeletion() async throws {
        let files = temporaryFiles()
        let older = (0..<500).map { entry("Entry \($0)") }
        try files.write(older, to: "history.json")
        let library = Library(files: files)
        let latest = entry("Latest")
        library.record(latest)
        XCTAssertEqual(library.history.count, 500)
        XCTAssertEqual(library.history.first, latest)
        XCTAssertEqual(library.history.last, older[498])

        library.delete(latest.id)
        XCTAssertEqual(Library(files: files).history, Array(older.dropLast()))
        library.clear()
        XCTAssertTrue(Library(files: files).history.isEmpty)
    }

    @MainActor
    func testHistoryOptOutSurvivesRestartAndSkipsNewEntries() async {
        let files = temporaryFiles()
        let library = Library(files: files)
        library.settings.keepHistory = false
        let next = Library(files: files)
        XCTAssertFalse(next.settings.keepHistory)
        next.record(entry("private"))
        XCTAssertTrue(next.history.isEmpty)
        XCTAssertTrue(Library(files: files).history.isEmpty)
    }

    @MainActor
    func testDamagedHistoryIsPreservedWhilePreferencesCanStillBeSaved() async throws {
        let files = temporaryFiles()
        try files.write("unknown format", to: "history.json")
        let library = Library(files: files)
        XCTAssertNotNil(library.issue)
        library.record(entry("unsaved"))
        library.clear()
        library.settings.toggle = true
        XCTAssertEqual(try files.read("history.json", as: String.self), "unknown format")
        XCTAssertTrue(Library(files: files).settings.toggle)
    }

    @MainActor
    func testUnreadablePreferencesDisableNewHistory() async throws {
        let files = temporaryFiles()
        try FileManager.default.createDirectory(at: files.directory, withIntermediateDirectories: true)
        let url = files.directory.appendingPathComponent("preferences.json")
        let broken = Data("{".utf8)
        try broken.write(to: url)
        let library = Library(files: files)
        XCTAssertNotNil(library.issue)
        library.settings.toggle.toggle()
        let latest = entry("dictated")
        library.record(latest)
        XCTAssertEqual(try Data(contentsOf: url), broken)
        XCTAssertFalse(library.settings.keepHistory)
        XCTAssertTrue(Library(files: files).history.isEmpty)
    }

    @MainActor
    func testProfileEditAndRemovalArePersistedByIdentifier() async throws {
        let files = temporaryFiles()
        let library = Library(files: files)
        var server = ProviderKind.compatible.preset()
        server.model = "test-editor"
        library.settings.save(server)
        library.settings.speechID = server.id
        library.settings.editor = .server(server.id)
        server.name = "Updated model provider"
        library.settings.save(server)
        let saved = Library(files: files)
        XCTAssertEqual(saved.settings.providers.filter { $0.id == server.id }, [server])
        XCTAssertEqual(saved.settings.speech, server)
        XCTAssertEqual(saved.settings.cleanup, server)

        saved.settings.removeProvider(id: server.id)
        let after = Library(files: files).settings
        XCTAssertNil(after.provider(server.id))
        XCTAssertNil(after.speechID)
        XCTAssertEqual(after.editor, .none)
        XCTAssertEqual(after.routing, "On this Mac")
    }

    func testClearingOneModelKeepsTheOtherRole() {
        var settings = Preferences()
        var profile = ProviderKind.ollama.preset()
        settings.speechID = profile.id
        settings.editor = .server(profile.id)
        profile.speechModel = ""
        settings.save(profile)
        XCTAssertNil(settings.speechID)
        XCTAssertEqual(settings.editor, .server(profile.id))
        profile.model = ""
        settings.save(profile)
        XCTAssertEqual(settings.editor, .none)
    }

    func testRemoteCleanupIsVisibleEvenWhenSpeechUsesLocalhost() {
        var settings = Preferences()
        let speech = ProviderKind.whisperCpp.preset()
        let cleanup = ProviderKind.groq.preset()
        settings.save(speech)
        settings.save(cleanup)
        settings.speechID = speech.id
        settings.editor = .server(cleanup.id)
        XCTAssertEqual(settings.routing, "Remote server")
        settings.removeProvider(id: cleanup.id)
        XCTAssertEqual(settings.editor, .none)
        XCTAssertEqual(settings.speechID, speech.id)
        XCTAssertEqual(settings.routing, "Local server")
    }
}
