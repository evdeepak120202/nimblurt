import Foundation
import Observation

struct LocalModelOption: Identifiable, Sendable {
    let id: String
    let title: String
    let size: String

    var canTranscribe: Bool { Self.supportsSpeech(id) }

    static let suggested = [
        LocalModelOption(id: "qwen3:4b-instruct", title: "Qwen 3 4B Instruct", size: "2.5 GB"),
        LocalModelOption(id: "llama3.2:3b", title: "Llama 3.2 3B", size: "2 GB"),
        LocalModelOption(id: "gemma4:e2b", title: "Gemma 4 E2B", size: "7.5 GB"),
    ]

    static func supportsSpeech(_ name: String) -> Bool {
        // Do not infer audio support for other family members or arbitrary aliases.
        ["gemma4:e2b", "gemma4:e4b"].contains(name.lowercased())
    }
}

/// Owned by the app so a download can continue when the user switches tabs.
@MainActor
@Observable
final class LocalModels {
    typealias Discover = @MainActor @Sendable () async throws -> [String]
    typealias Pull = @MainActor @Sendable (String, @escaping OllamaDownload.Progress) async throws -> Void

    private(set) var installed: [String] = []
    private(set) var connected = false
    private(set) var loading = false
    private(set) var downloading: String?
    private(set) var progress: String?
    var issue: String?

    private let discover: Discover
    private let pull: Pull
    @ObservationIgnored private var scan: Task<[String], Error>?
    @ObservationIgnored private var transfer: Task<Void, Never>?

    init(
        discover: @escaping Discover = {
            var server = ProviderKind.ollama.preset()
            server.timeout = 2
            return try await ProviderClient.models(server, apiKey: "")
        },
        pull: @escaping Pull = OllamaDownload.pull
    ) {
        self.discover = discover
        self.pull = pull
    }

    func refresh(waitForStart: Bool = false) async {
        guard !Task.isCancelled, transfer == nil else { return }
        let previous = scan
        previous?.cancel()
        loading = true
        issue = nil
        let request = Task { [discover] in
            // Serialize scans even if the old URLSession task takes time to unwind.
            _ = await previous?.result
            let deadline = ContinuousClock.now + .seconds(8)
            while true {
                try Task.checkCancellation()
                do { return try await discover() } catch {
                    guard waitForStart, .now < deadline else { throw error }
                    try await Task.sleep(for: .milliseconds(250))
                }
            }
        }
        scan = request
        let result = await withTaskCancellationHandler {
            await request.result
        } onCancel: {
            request.cancel()
        }
        guard scan == request else { return }
        scan = nil
        loading = false
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let names):
            connected = true
            installed = names
        case .failure(let error):
            connected = false
            installed = []
            // A stopped local server is normal when the page first opens.
            if waitForStart { issue = error.localizedDescription }
        }
    }

    func download(_ tag: String) {
        guard transfer == nil else { return }
        guard LocalModelOption.suggested.contains(where: { $0.id == tag }) else {
            issue = "Choose a supported local model."
            return
        }
        scan?.cancel()
        scan = nil
        loading = false
        issue = nil
        downloading = tag
        progress = "Starting download…"
        transfer = Task { [weak self, pull] in
            do {
                try Task.checkCancellation()
                try await pull(tag) { [weak self] value in
                    guard !Task.isCancelled, self?.downloading == tag else { return }
                    self?.progress = value
                }
                try Task.checkCancellation()
                self?.clearTransfer()
                await self?.refresh()
            } catch {
                guard !Task.isCancelled else { return }
                self?.clearTransfer()
                if !(error is CancellationError) { self?.issue = error.localizedDescription }
            }
        }
    }

    func cancelDownload() {
        transfer?.cancel()
        clearTransfer()
    }

    private func clearTransfer() {
        transfer = nil
        downloading = nil
        progress = nil
    }

    deinit {
        scan?.cancel()
        transfer?.cancel()
    }
}
