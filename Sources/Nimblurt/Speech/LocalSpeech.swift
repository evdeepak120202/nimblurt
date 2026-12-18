import AVFoundation
import Speech

extension SpeechCapture {
    static func transcribe(file: URL, locale: String, hints: [String]) async throws -> String {
        try Task.checkCancellation()
        let requested = Locale(identifier: locale)
        let vocabulary = Array(hints.filter { !$0.isEmpty }.prefix(100))
        let text: String
        if #available(macOS 26, *), SpeechTranscriber.isAvailable,
            let supported = await SpeechTranscriber.supportedLocale(equivalentTo: requested),
            await SpeechTranscriber.installedLocales.contains(supported)
        {
            text = try await analyze(file: file, locale: supported, hints: vocabulary)
        } else {
            text = try await recognize(file: file, locale: requested, hints: vocabulary)
        }
        try Task.checkCancellation()
        let transcript = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { throw SpeechCaptureError.noWords }
        return transcript
    }

    @available(macOS 26, *)
    private static func analyze(file: URL, locale: Locale, hints: [String]) async throws -> String {
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [module])
        if !hints.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = hints
            try await analyzer.setContext(context)
        }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await analyzer.start(inputAudioFile: AVAudioFile(forReading: file), finishAfterFile: true)
            var transcript = ""
            // Final segments carry their own language-appropriate whitespace.
            for try await segment in module.results where segment.isFinal {
                transcript.append(contentsOf: segment.text.characters)
            }
            return transcript
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    /// Older OS versions and languages without an installed SpeechTranscriber
    /// may still have a local Dictation model. Never submit a network request.
    private static func recognize(file: URL, locale: Locale, hints: [String]) async throws -> String {
        try Task.checkCancellation()
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        try Task.checkCancellation()
        guard status == .authorized else { throw SpeechCaptureError.speechPermission }
        guard let recognizer = SFSpeechRecognizer(locale: locale),
            recognizer.locale.language.languageCode == locale.language.languageCode,
            recognizer.supportsOnDeviceRecognition, recognizer.isAvailable
        else {
            throw SpeechCaptureError.unavailable(locale.identifier)
        }

        let audio = try AVAudioFile(forReading: file)
        let frames = AVAudioFrameCount(audio.processingFormat.sampleRate * 55)
        if audio.length <= frames {
            return try await recognizePart(file, using: recognizer, hints: hints)
        }

        // Stay within the legacy recognizer's one-minute limit, cutting at
        // a quiet point near each boundary instead of in the middle of a word.
        var pieces: [String] = []
        while audio.framePosition < audio.length {
            try Task.checkCancellation()
            let url = try AudioWorkspace.newRecording()
            defer { try? FileManager.default.removeItem(at: url) }
            try writeSegment(from: audio, frames: frames, to: url)
            pieces.append(try await recognizePart(url, using: recognizer, hints: hints))
        }
        return pieces.joined(separator: " ")
    }

    private static func writeSegment(from audio: AVAudioFile, frames: AVAudioFrameCount, to url: URL) throws {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: frames)
        else { throw SpeechCaptureError.format }
        try audio.read(into: buffer)
        guard buffer.frameLength > 0 else { throw SpeechCaptureError.noAudio }
        if audio.framePosition < audio.length, let samples = buffer.floatChannelData?[0] {
            let window = Int(buffer.format.sampleRate / 10)
            let end = Int(buffer.frameLength)
            var minimum = Float.infinity
            for start in stride(from: end - window, through: max(0, end - window * 50), by: -window) {
                let power = UnsafeBufferPointer(start: samples + start, count: window).reduce(Float(0)) {
                    $0 + abs($1)
                }
                if power < minimum {
                    minimum = power
                    buffer.frameLength = AVAudioFrameCount(start + window / 2)
                }
            }
            audio.framePosition -= AVAudioFramePosition(end - Int(buffer.frameLength))
        }
        let segment = try AVAudioFile(forWriting: url, settings: audio.fileFormat.settings)
        try segment.write(from: buffer)
    }

    private static func recognizePart(
        _ file: URL, using recognizer: SFSpeechRecognizer,
        hints: [String]
    ) async throws -> String {
        let request = SFSpeechURLRecognitionRequest(url: file)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        request.addsPunctuation = true
        request.contextualStrings = hints
        let (stream, sink) = AsyncThrowingStream<String, Error>.makeStream()
        let task = recognizer.recognitionTask(with: request) { result, error in
            if let result, result.isFinal {
                sink.yield(result.bestTranscription.formattedString)
                sink.finish()
            } else if let error {
                sink.finish(throwing: error)
            }
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(75))
            sink.finish(throwing: SpeechCaptureError.unavailable(recognizer.locale.identifier))
        }
        defer {
            timeout.cancel()
            if task.state != .completed { task.cancel() }
        }
        for try await text in stream { return text }
        throw CancellationError()
    }
}
