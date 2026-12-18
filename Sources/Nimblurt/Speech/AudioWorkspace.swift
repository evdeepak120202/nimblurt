import Foundation

/// Isolate each process so quitting never deletes another instance's recording.
enum AudioWorkspace {
    private static let root = FileManager.default.temporaryDirectory
        .appending(path: "app.nimblurt.mac", directoryHint: .isDirectory)
    private static let session = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    static func newRecording() throws -> URL {
        try FileManager.default.createDirectory(
            at: session, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        return session.appending(path: UUID().uuidString + ".wav")
    }

    static func close() { try? FileManager.default.removeItem(at: session) }
}
