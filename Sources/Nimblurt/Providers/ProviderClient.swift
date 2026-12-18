import Foundation

enum ProviderClient {
    private struct Tags: Decodable {
        struct Tag: Decodable {
            let name: String?
            let model: String?
            let remoteHost: String?
        }
        let models: [Tag]
    }
    private struct Catalogue: Decodable {
        struct Item: Decodable { let id: String }
        let data: [Item]
    }
    private struct Health: Decodable { let status: String }
    private struct Reply: Decodable {
        struct Message: Decodable { let content: String? }
        struct Choice: Decodable {
            let message: Message
            let finishReason: String?
        }
        let choices: [Choice]?
        let message: Message?
        let doneReason: String?
    }
    private struct Transcript: Decodable { let text: String }

    static func models(_ provider: Provider, apiKey: String? = nil, session: URLSession = session)
        async throws -> [String]
    {
        let names: [String]
        switch provider.kind {
        case .ollama:
            let request = URLRequest(url: try provider.endpoint("api/tags"))
            let tags: Tags = try await send(request, provider: provider, apiKey: apiKey, session: session)
            names = tags.models.compactMap { tag in
                guard let name = tag.name ?? tag.model else { return nil }
                if provider.isLocal && (isCloudTag(name) || !(tag.remoteHost ?? "").isEmpty) { return nil }
                return name
            }
        case .whisperCpp:
            // whisper-server owns its loaded model and has no model list endpoint.
            let request = URLRequest(url: try provider.endpoint("health"))
            let health: Health = try await send(
                request, provider: provider, apiKey: apiKey, session: session)
            guard health.status == "ok" else {
                throw ProviderError("The transcription server is still loading.")
            }
            return []
        default:
            let request = URLRequest(url: try provider.endpoint("models"))
            let catalogue: Catalogue = try await send(
                request, provider: provider, apiKey: apiKey, session: session)
            names = catalogue.data.map(\.id)
        }
        return Set(names.filter { !$0.isEmpty }).sorted()
    }

    static func complete(
        _ provider: Provider, system: String, text: String,
        apiKey: String? = nil, session: URLSession = session
    ) async throws -> String {
        guard provider.kind.supportsChat else {
            throw ProviderError("Select a text provider for cleanup.")
        }
        let model = try checkedModel(provider, speech: false)
        let isOllama = provider.kind == .ollama
        let url = try provider.endpoint(isOllama ? "api/chat" : "chat/completions")
        var body: [String: Any] = [
            "model": model,
            "stream": false,
            "messages": [["role": "system", "content": system], ["role": "user", "content": text]],
        ]
        if isOllama {
            body["options"] =
                ["temperature": provider.temperature, "num_ctx": provider.contextWindow] as [String: Any]
            if model.lowercased().contains("gpt-oss") {
                body["think"] = "low"
            } else {
                body["think"] = false
            }
        } else {
            if provider.kind == .llamaCpp {
                body["chat_template_kwargs"] = ["enable_thinking": false]
            }
            let fixedSampling =
                provider.kind == .openAI
                && ["gpt-5", "gpt-6", "o1", "o3", "o4"].contains {
                    model.lowercased().hasPrefix($0)
                }
            if !fixedSampling { body["temperature"] = provider.temperature }
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let reply: Reply = try await send(request, provider: provider, apiKey: apiKey, session: session)
        let choice = reply.choices?.first
        if let reason = reply.doneReason ?? choice?.finishReason, reason != "stop" {
            throw ProviderError(
                "The text model stopped before finishing. Try a shorter recording or increase its context window."
            )
        }
        return try cleanedContent(reply.message?.content ?? choice?.message.content ?? "")
    }

    static func transcribe(
        _ provider: Provider, file: URL, locale: String, hints: [String],
        apiKey: String? = nil, session: URLSession = session
    ) async throws -> String {
        guard provider.kind.supportsSpeech else {
            throw ProviderError("Select a speech provider for transcription.")
        }
        let path: String
        switch provider.kind {
        case .whisperCpp: path = "inference"
        case .ollama: path = "v1/audio/transcriptions"
        default: path = "audio/transcriptions"
        }

        var request = URLRequest(url: try provider.endpoint(path))
        var form = AudioForm()
        let model = provider.kind == .whisperCpp ? "" : try checkedModel(provider, speech: true)
        if !model.isEmpty { form.field("model", model) }
        form.field("response_format", "json")
        if let language = locale.split(whereSeparator: { $0 == "-" || $0 == "_" }).first?.lowercased(),
            language != "auto", !language.isEmpty
        {
            form.field(model.hasPrefix("gpt-transcribe") ? "languages[]" : "language", language)
        } else if provider.kind == .whisperCpp {
            form.field("language", "auto")
        }
        if !hints.isEmpty {
            form.field("prompt", String(hints.prefix(50).joined(separator: ", ").prefix(500)))
        }
        try form.attach(file, to: &request)
        let response: Transcript = try await send(
            request, provider: provider, apiKey: apiKey, session: session)
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw ProviderError("No speech was detected. Check the microphone and try again.")
        }
        return text
    }

    private static func isCloudTag(_ model: String) -> Bool {
        let name = model.lowercased()
        return name.hasSuffix(":cloud") || name.hasSuffix("-cloud") || name.hasSuffix("@cloud")
    }

    private static func checkedModel(_ provider: Provider, speech: Bool) throws -> String {
        let model = (speech ? provider.speechModel : provider.model).trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !model.isEmpty else {
            throw ProviderError("Choose a \(speech ? "speech" : "text") model for \(provider.name).")
        }
        if provider.kind == .ollama && provider.isLocal && isCloudTag(model) {
            throw ProviderError(
                "This Ollama tag routes to the cloud. Choose a downloaded model for the local server.")
        }
        return model
    }

    private static func cleanedContent(_ content: String) throws -> String {
        // Some servers emit inline reasoning, even with thinking disabled.
        var text = content
        for tag in ["think", "thinking", "analysis"] {
            if let end = text.range(of: "</\(tag)>", options: [.caseInsensitive, .backwards]) {
                text = String(text[end.upperBound...])
            }
            if text.range(of: "<\(tag)>", options: .caseInsensitive) != nil {
                throw ProviderError("The text model returned incomplete reasoning. Try a different model.")
            }
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains("<|channel|>") else {
            throw ProviderError("The text model returned no usable answer. Try a different model.")
        }
        return text
    }
}

/// The file name is constant so local paths and recording metadata never enter the form.
private struct AudioForm {
    private let boundary = UUID().uuidString
    private var data = Data()

    mutating func field(_ name: String, _ value: String) {
        data.append(
            contentsOf:
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8
        )
    }

    mutating func attach(_ file: URL, to request: inout URLRequest) throws {
        guard file.isFileURL, file.pathExtension.lowercased() == "wav" else {
            throw ProviderError("The speech provider needs a local WAV file.")
        }
        let audio = try Data(contentsOf: file, options: .mappedIfSafe)
        guard !audio.isEmpty else { throw ProviderError("The recording is empty.") }
        data.append(
            contentsOf:
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\n"
                .utf8)
        data.append(contentsOf: "Content-Type: audio/wav\r\n\r\n".utf8)
        data.append(audio)
        data.append(contentsOf: "\r\n--\(boundary)--\r\n".utf8)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue(
            "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    }
}
