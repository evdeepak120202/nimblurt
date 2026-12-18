import Foundation
import XCTest

@testable import Nimblurt

/// All requests are intercepted before reaching the network. Each path supplies
/// its own fixture, so concurrent tests never share mutable response state.
private final class FixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    private func body() throws -> Data {
        if let data = request.httpBody { return data }
        let stream = try XCTUnwrap(request.httpBodyStream)
        stream.open()
        defer { stream.close() }
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 1024)
        while true {
            let count = stream.read(&chunk, maxLength: chunk.count)
            if count == 0 { return data }
            if count < 0 { throw URLError(.cannotDecodeContentData) }
            data.append(chunk, count: count)
        }
    }

    override func startLoading() {
        do {
            let url = try XCTUnwrap(request.url)
            let authorization = request.value(forHTTPHeaderField: "Authorization")
            XCTAssertEqual(authorization, url.path == "/api/pull" ? nil : "Bearer test-key")
            let (status, json) = try response(for: url.path)
            let http = try XCTUnwrap(
                HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil))
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(json.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    private func response(for path: String) throws -> (Int, String) {
        switch path {
        case "/api/pull":
            XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:11434/api/pull")
            XCTAssertEqual(request.httpMethod, "POST")
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body()) as? [String: Any])
            XCTAssertEqual(object["stream"] as? Bool, true)
            switch object["model"] as? String {
            case "qwen3:4b-instruct":
                return (
                    200,
                    """
                    {"status":"pulling manifest"}
                    {"status":"pulling abc","completed":1200000000,"total":2500000000}
                    {"status":"verifying sha256 digest"}
                    {"status":"writing manifest"}
                    {"status":"success"}
                    """
                )
            case "llama3.2:3b": return (200, #"{"error":"no space left on device"}"#)
            case "gemma4:e2b": return (200, #"{"status":"pulling manifest"}"#)
            default:
                XCTFail("Unapproved tag reached the server")
                return (400, "")
            }
        case "/api/tags":
            XCTAssertEqual(request.httpMethod, "GET")
            return (
                200,
                #"{"models":[{"name":"qwen3:4b"},{"model":"llama3.2:3b"},{"name":"x:cloud"},{"name":"stub","remote_host":"example.org"}]}"#
            )
        case "/health": return (200, #"{"status":"ok"}"#)
        case "/v1/models": return (200, #"{"data":[{"id":"b"},{"id":"a"},{"id":"a"}]}"#)
        case "/api/chat", "/v1/chat/completions":
            XCTAssertEqual(request.httpMethod, "POST")
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body()) as? [String: Any])
            let messages = try XCTUnwrap(object["messages"] as? [[String: String]])
            XCTAssertEqual(
                messages,
                [["role": "system", "content": "Edit."], ["role": "user", "content": "Testing."]])
            XCTAssertEqual(object["stream"] as? Bool, false)
            if path == "/api/chat" {
                let options = try XCTUnwrap(object["options"] as? [String: Any])
                XCTAssertEqual(options["num_ctx"] as? Int, 4096)
                XCTAssertEqual(options["temperature"] as? Double, 0.25)
                if object["model"] as? String == "gpt-oss:20b" {
                    XCTAssertEqual(object["think"] as? String, "low")
                } else {
                    XCTAssertEqual(object["think"] as? Bool, false)
                }
                return (
                    200, #"{"message":{"thinking":"omitted","content":" Testing! "},"done_reason":"stop"}"#
                )
            }
            XCTAssertEqual(object["temperature"] as? Double, 0.25)
            return (
                200, #"{"choices":[{"message":{"content":"<think>internal\nreasoning</think> Testing!"}}]}"#
            )
        case "/inference", "/v1/audio/transcriptions", "/openai/v1/audio/transcriptions":
            let multipart = String(decoding: try body(), as: UTF8.self)
            XCTAssertTrue(
                request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix(
                    "multipart/form-data; boundary=") == true)
            XCTAssertTrue(multipart.contains("name=\"prompt\"\r\n\r\nNimblurt, Zonda"))
            XCTAssertTrue(multipart.contains("name=\"file\"; filename=\"speech.wav\""))
            XCTAssertTrue(multipart.contains("Content-Type: audio/wav\r\n\r\nRIFFaudio"))
            XCTAssertFalse(multipart.contains("private-filename"))
            let multilingual = multipart.contains("gpt-transcribe")
            let field = multilingual ? "languages[]" : "language"
            XCTAssertTrue(multipart.contains("name=\"\(field)\"\r\n\r\nfr\r\n"))
            XCTAssertEqual(multipart.contains("name=\"model\""), path != "/inference")
            return (200, #"{"text":" Bonjour.\n"}"#)
        case "/credentials/models": return (401, #"{"error":"sensitive"}"#)
        case "/redirect/models": return (307, "")
        case "/invalid/models": return (200, "nonsense")
        case "/partial/chat/completions":
            return (200, #"{"choices":[{"message":{"content":"partial"},"finish_reason":"length"}]}"#)
        case "/reasoning/chat/completions":
            return (200, #"{"choices":[{"message":{"content":"<think>internal"}}]}"#)
        default:
            XCTFail("Unexpected route \(path)")
            return (400, "")
        }
    }
}

final class ProviderTests: XCTestCase {
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FixtureProtocol.self]
        return URLSession(configuration: configuration)
    }()

    @MainActor
    func testDownloadStreamsAndWaitsForSuccess() async throws {
        var messages: [String] = []
        try await OllamaDownload.pull("qwen3:4b-instruct", session: session) { messages.append($0) }
        XCTAssertEqual(messages.first, "Checking model…")
        XCTAssertTrue(messages.contains { $0.contains("(48%)") })
        XCTAssertEqual(messages.suffix(3), ["Verifying model…", "Saving model…", "Model ready"])
    }

    func testDownloadRejectsUnapprovedModelsAndIncompleteStreams() async {
        for (tag, message) in [
            ("evil/model", "supported local model"), ("llama3.2:3b", "disk space"),
            ("gemma4:e2b", "ended early"),
        ] {
            do {
                try await OllamaDownload.pull(tag, session: session) { _ in }
                XCTFail("Expected a download error")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains(message))
            }
        }
    }

    func testCancellingDownload() async {
        let local = session
        let operation = Task {
            try await OllamaDownload.pull("qwen3:4b-instruct", session: local) { message in
                if message.contains("(48%)") { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do {
            try await operation.value
            XCTFail("Cancelled download completed")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testAddressValidation() throws {
        var p = ProviderKind.compatible.preset()
        for url in [
            "http://127.0.0.1:1000/v1", "http://[::1]/v1", "http://localhost", "http://LOCALHOST:8000",
        ] {
            p.baseURL = url
            XCTAssertTrue(p.isLocal, url)
            XCTAssertNoThrow(try p.validatedBaseURL())
        }
        p.baseURL = "https://api.example.org/v1"
        XCTAssertFalse(p.isLocal)
        XCTAssertNoThrow(try p.validatedBaseURL())
        for url in [
            "https://key@example.org", "http://localhost.foo", "http://127.0.0.1.example.org",
            "http://localhost@server", "https://127.0.0.1:98765", "file:///etc", "https://server?q=token",
            "http://192.168.1.1:1234", "http://localhost/#fragment", "https://",
        ] {
            p.baseURL = url
            XCTAssertThrowsError(try p.validatedBaseURL(), url)
        }
    }

    func testDiscovery() async throws {
        var ollama = ProviderKind.ollama.preset()
        ollama.baseURL += "/api/"
        let local = try await ProviderClient.models(ollama, apiKey: "test-key", session: session)
        XCTAssertEqual(local, ["llama3.2:3b", "qwen3:4b"])
        let whisper = try await ProviderClient.models(
            ProviderKind.whisperCpp.preset(), apiKey: "test-key", session: session)
        XCTAssertTrue(whisper.isEmpty)
        let models = try await ProviderClient.models(
            ProviderKind.lmStudio.preset(), apiKey: "test-key", session: session)
        XCTAssertEqual(models, ["a", "b"])
    }

    func testChatUsesRoleAndModelSettingsAndFiltersReasoning() async throws {
        var oss = ProviderKind.ollama.preset()
        oss.model = "gpt-oss:20b"
        for var p in [ProviderKind.ollama.preset(), oss, ProviderKind.llamaCpp.preset()] {
            p.contextWindow = 4096
            p.temperature = 0.25
            let response = try await ProviderClient.complete(
                p, system: "Edit.", text: "Testing.", apiKey: "test-key", session: session)
            XCTAssertEqual(response, "Testing!")
        }
    }

    func testAudioUploads() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(
            "private-filename-\(UUID()).wav")
        try Data("RIFFaudio".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        for kind in [ProviderKind.ollama, .whisperCpp, .groq, .openAI, .compatible] {
            let response = try await ProviderClient.transcribe(
                kind.preset(), file: file, locale: "fr-CA",
                hints: ["Nimblurt", "Zonda"], apiKey: "test-key", session: session)
            XCTAssertEqual(response, "Bonjour.")
        }
    }

    func testResponseErrorsDoNotEchoSecrets() async {
        for path in ["credentials", "redirect", "invalid"] {
            var p = ProviderKind.compatible.preset()
            p.baseURL = "https://example.org/\(path)"
            do {
                _ = try await ProviderClient.models(p, apiKey: "test-key", session: session)
                XCTFail("Expected a provider error")
            } catch {
                XCTAssertTrue(error is ProviderError)
                XCTAssertFalse(error.localizedDescription.contains("test-key"))
                XCTAssertFalse(error.localizedDescription.contains("sensitive"))
            }
        }
    }

    func testIncompleteAnswersAndCloudTagsFailClosed() async {
        var cloud = ProviderKind.ollama.preset()
        cloud.model = "something:cloud"
        var partial = ProviderKind.llamaCpp.preset()
        partial.baseURL = "http://localhost/partial"
        var reasoning = partial
        reasoning.baseURL = "http://localhost/reasoning"
        for p in [partial, reasoning, cloud] {
            do {
                _ = try await ProviderClient.complete(
                    p, system: "", text: "", apiKey: "test-key", session: session)
                XCTFail("Expected a provider error")
            } catch {
                XCTAssertTrue(error is ProviderError)
            }
        }
    }
}
