import Foundation

/// A redirect could forward both the key and a recording outside the configured server.
final class DenyRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

extension ProviderClient {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }()

    static func send<T: Decodable>(
        _ request: URLRequest, provider: Provider, apiKey: String?, session: URLSession
    ) async throws -> T {
        try Task.checkCancellation()
        let token = try (apiKey ?? readKey(for: provider)).trimmingCharacters(
            in: .whitespacesAndNewlines)
        var request = request
        guard !token.contains(where: { $0.isWhitespace || $0.isNewline }) else {
            throw ProviderError("Check the API key for extra spaces or line breaks.")
        }
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else if provider.kind == .openAI || provider.kind == .groq {
            throw ProviderError("Enter an API key for \(provider.name).")
        }
        request.timeoutInterval = max(1, provider.timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: DenyRedirects())
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .timedOut:
                throw ProviderError(
                    "\(provider.name) timed out. Try a smaller model or increase the timeout.")
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost:
                throw ProviderError(
                    "Couldn’t reach \(provider.name). Check the server address and make sure it’s running.")
            default: throw error
            }
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError("No HTTP response from \(provider.name).")
        }
        guard (200...299).contains(http.statusCode) else {
            let message: String
            switch http.statusCode {
            case 300...399: message = "Redirect blocked. Enter the final server address."
            case 401, 403: message = "Check the API key and access to this model."
            case 404: message = "Check the base URL and make sure the model is installed and available."
            case 413: message = "The recording is too large for this server. Try a shorter recording."
            case 429: message = "The server’s rate limit or quota was reached."
            case 503: message = "The server is still starting or loading a model. Try again shortly."
            default: message = "Check the provider settings and the model’s supported features."
            }
            // Error bodies can contain recordings, dictated text or API keys. Never echo them.
            throw ProviderError("\(provider.name) (HTTP \(http.statusCode)). \(message)")
        }
        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return try decoder.decode(T.self, from: data)
        } catch {
            throw ProviderError(
                "Unexpected response from \(provider.name). Check the API type and base URL.")
        }
    }
}
