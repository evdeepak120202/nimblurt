import Foundation

enum OllamaDownload {
    typealias Progress = @MainActor @Sendable (String) -> Void

    static func pull(_ model: String, progress: @escaping Progress) async throws {
        try await pull(model, session: ProviderClient.session, progress: progress)
    }

    static func pull(_ model: String, session: URLSession, progress: @escaping Progress) async throws {
        try Task.checkCancellation()
        guard ["qwen3:4b-instruct", "llama3.2:3b", "gemma4:e2b"].contains(model),
            let url = URL(string: "http://127.0.0.1:11434/api/pull")
        else { throw ProviderError("Choose a supported local model.") }

        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "stream": true])
        await progress("Checking model…")
        do {
            try Task.checkCancellation()
            let (bytes, response) = try await session.bytes(for: request, delegate: DenyRedirects())
            let task = bytes.task
            defer { task.cancel() }
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw ProviderError("Ollama refused the download. Check the local server on port 11434.")
            }
            try await withTaskCancellationHandler {
                var lastMessage = "Checking model…"
                let decoder = JSONDecoder()
                for try await line in bytes.lines where !line.isEmpty {
                    try Task.checkCancellation()
                    guard let event = try? decoder.decode(Event.self, from: Data(line.utf8)) else {
                        throw ProviderError("Ollama returned unreadable download progress. Try again.")
                    }
                    let message = try event.message()
                    if message != lastMessage {
                        await progress(message)
                        lastMessage = message
                    }
                    if event.status == "success" { return }
                }
                try Task.checkCancellation()
                throw ProviderError("The download ended early. Try again to resume.")
            } onCancel: {
                task.cancel()
            }
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            if error is URLError {
                throw ProviderError(
                    "Lost contact with Ollama. Check that it’s running, then retry the download.")
            }
            throw error
        }
    }

    private struct Event: Decodable {
        let status: String?
        let error: String?
        let total: Int64?
        let completed: Int64?

        func message() throws -> String {
            if let error {
                if error.localizedCaseInsensitiveContains("no space") {
                    throw ProviderError("Free up disk space before downloading this model.")
                }
                throw ProviderError(
                    "Ollama couldn’t download this model. Check your internet connection and try again.")
            }
            guard let status else { throw ProviderError("Missing progress information from Ollama.") }
            if status == "success" { return "Model ready" }
            if status.hasPrefix("verifying") { return "Verifying model…" }
            if status.hasPrefix("writing") { return "Saving model…" }
            if status == "pulling manifest" { return "Checking model…" }
            guard let total, total > 0, let completed else { return "Downloading model files…" }
            let count = min(max(0, completed), total)
            let percent = Int(Double(count) / Double(total) * 100)
            let received = ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
            let size = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
            return "Downloading \(received) of \(size) (\(percent)%)"
        }
    }
}
