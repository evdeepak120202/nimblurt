import Foundation
import Observation

struct Entry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    let text: String
    let raw: String
    let source: String
    let duration: TimeInterval
}

struct LocalFiles {
    let directory: URL

    static let standard = LocalFiles(
        directory: URL.applicationSupportDirectory.appending(path: "Nimblurt", directoryHint: .isDirectory)
    )

    func read<Value: Decodable>(_ name: String, as: Value.Type) throws -> Value? {
        let url = directory.appending(path: name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
    }

    func write<Value: Encodable>(_ value: Value, to name: String) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(value).write(to: directory.appending(path: name), options: .atomic)
    }
}

@MainActor @Observable
final class Library {
    private let files: LocalFiles
    private let settingsFile = "preferences.json"
    private let historyFile = "history.json"
    private var unreadable = Set<String>()

    var issue: String?
    var settings = Preferences() {
        didSet { if settings != oldValue { persist(settings, to: settingsFile) } }
    }
    private(set) var history: [Entry] = [] {
        didSet { persist(history, to: historyFile) }
    }

    init(files: LocalFiles = .standard) {
        self.files = files
        settings = load(settingsFile) ?? settings
        history = load(historyFile) ?? []
        if unreadable.contains(settingsFile) { settings.keepHistory = false }
    }

    func record(_ entry: Entry) {
        guard settings.keepHistory else { return }
        history = [entry] + history.prefix(499)
    }

    func delete(_ id: UUID) { history.removeAll { $0.id == id } }
    func clear() { history = [] }

    // Do not overwrite files created by a newer or incompatible version.
    private func load<Value: Decodable>(_ name: String) -> Value? {
        do {
            return try files.read(name, as: Value.self)
        } catch {
            unreadable.insert(name)
            issue =
                "Couldn’t read \(name). Changes won’t be saved until the file is recovered. \(error.localizedDescription)"
            return nil
        }
    }

    private func persist<Value: Encodable>(_ value: Value, to name: String) {
        guard !unreadable.contains(name) else { return }
        do { try files.write(value, to: name) } catch {
            issue = "Couldn’t save \(name). \(error.localizedDescription)"
        }
    }
}
