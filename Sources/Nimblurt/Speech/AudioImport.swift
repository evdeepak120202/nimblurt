import AVFoundation

enum AudioImport {
    enum Failure: LocalizedError {
        case unreadable, tooLong

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return "Couldn’t read audio from that file. Try a WAV, M4A, MP3 or AIFF recording."
            case .tooLong: return "Choose a recording that’s 10 minutes or shorter."
            }
        }
    }

    /// Decode in bounded chunks off the main actor. The caller owns the returned
    /// temporary WAV. The original file is only ever opened for reading.
    @concurrent
    static func normalize(_ url: URL) async throws -> URL {
        try Task.checkCancellation()
        guard url.isFileURL else { throw Failure.unreadable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
            let source = try? AVAudioFile(forReading: url)
        else { throw Failure.unreadable }
        let format = source.processingFormat
        guard format.sampleRate.isFinite, format.sampleRate >= 1,
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192)
        else { throw Failure.unreadable }

        let maxFrames = format.sampleRate * 600
        guard Double(source.length) <= maxFrames else { throw Failure.tooLong }
        let writer = try DictationWAV()
        var frames: AVAudioFramePosition = 0
        while true {
            try Task.checkCancellation()
            do { try source.read(into: buffer) } catch let error as NSError
                where error.domain == NSOSStatusErrorDomain && error.code == eofErr
            {
                break
            } catch { throw Failure.unreadable }
            if buffer.frameLength == 0 { break }
            // Compressed audio can report an approximate length in its header.
            frames += AVAudioFramePosition(buffer.frameLength)
            guard Double(frames) <= maxFrames else { throw Failure.tooLong }
            do { _ = try writer.append(buffer) } catch SpeechCaptureError.format { throw Failure.unreadable }
        }
        guard frames > 0 else { throw Failure.unreadable }
        try Task.checkCancellation()
        return try writer.finish()
    }
}
