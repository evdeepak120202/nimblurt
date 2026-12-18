import AppKit
import Darwin
import Observation

/// Manages only the server launched by an explicit click inside Nimblurt.
/// A separately running Ollama server stays under its owner's control.
@MainActor
@Observable
final class OllamaService: NSObject {
    @ObservationIgnored private var child: Process?
    @ObservationIgnored private var stopping = false
    var issue: String?

    var installed: Bool { Self.runtime != nil }
    private(set) var running = false

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(willTerminate),
            name: NSApplication.willTerminateNotification, object: nil
        )
    }

    func start() {
        guard child == nil else { return }
        guard let runtime = Self.runtime else {
            issue = "Install Ollama or run Scripts/setup-ollama.sh in the Nimblurt project."
            return
        }
        guard Self.portIsAvailable else {
            issue = "Port 11434 is in use. If Ollama is already running, you can use it directly."
            return
        }
        issue = nil
        let process = Process()
        process.executableURL = runtime
        process.arguments = ["serve"]
        var environment = ProcessInfo.processInfo.environment
        environment["OLLAMA_HOST"] = "127.0.0.1:11434"
        environment["OLLAMA_NO_CLOUD"] = "1"
        environment["OLLAMA_NOPRUNE"] = "1"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            Task { @MainActor in
                guard let self, self.child === finished else { return }
                self.child = nil
                self.running = false
                if !self.stopping {
                    self.issue =
                        "Ollama stopped unexpectedly (\(finished.terminationStatus)). Check the installation and port 11434."
                }
                self.stopping = false
            }
        }
        do {
            try process.run()
            child = process
            running = process.isRunning
        } catch {
            issue = "Ollama couldn’t start. \(error.localizedDescription)"
        }
    }

    func stop() {
        guard let child, child.isRunning, !stopping else { return }
        stopping = true
        child.terminate()
    }

    @objc private func willTerminate(_ notification: Notification) { stop() }

    deinit {
        if let child, child.isRunning, !stopping { child.terminate() }
    }

    private static var runtime: URL? {
        let files = FileManager.default
        let candidates = [
            files.homeDirectoryForCurrentUser.appending(
                path: "Library/Application Support/Nimblurt/Tools/ollama/ollama"),
            URL(filePath: "/Applications/Ollama.app/Contents/Resources/ollama"),
            URL(filePath: "/opt/homebrew/bin/ollama"),
            URL(filePath: "/usr/local/bin/ollama"),
        ]
        return candidates.first { candidate in
            var directory: ObjCBool = false
            return files.fileExists(atPath: candidate.path, isDirectory: &directory)
                && !directory.boolValue && files.isExecutableFile(atPath: candidate.path)
        }
    }

    // Probe by binding, without sending a request to an unknown service on this port.
    private static var portIsAvailable: Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        var reuse: Int32 = 1
        setsockopt(
            descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout.size(ofValue: reuse)))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(11434).bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }
}
