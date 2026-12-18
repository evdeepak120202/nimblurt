import AVFoundation

enum SpeechCaptureError: LocalizedError {
    case alreadyRecording, microphonePermission, disconnected, noAudio, format
    case speechPermission
    case unavailable(String)
    case noWords

    var errorDescription: String? {
        switch self {
        case .alreadyRecording: return "Finish the current recording before starting another."
        case .microphonePermission:
            return
                "Allow Nimblurt to use the microphone in System Settings → Privacy & Security → Microphone."
        case .disconnected: return "Microphone unavailable. Check the connection or select a different input."
        case .noAudio: return "No audio captured. Check the input and wait for the microphone to start."
        case .format: return "Couldn’t convert audio from this microphone. Try another input."
        case .speechPermission:
            return "Allow Nimblurt in System Settings → Privacy & Security → Speech Recognition."
        case .unavailable(let locale):
            return
                "On-device speech is unavailable for \(locale). Add the language in Keyboard → Dictation or choose another transcription model."
        case .noWords: return "No speech detected. Try speaking closer to the microphone."
        }
    }
}

@MainActor
final class SpeechCapture {
    private var recorder: MicrophoneRecorder?

    static func microphones() -> [(id: String, name: String)] {
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        )
        return session.devices.map { ($0.uniqueID, $0.localizedName) }
    }

    func start(deviceID: String, onLevel: @escaping (Float) -> Void) async throws {
        guard recorder == nil else { throw SpeechCaptureError.alreadyRecording }
        let current = MicrophoneRecorder()
        recorder = current
        do {
            try Task.checkCancellation()
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                throw SpeechCaptureError.microphonePermission
            }
            // The user can cancel or start again while a permission sheet is open.
            guard recorder === current, !Task.isCancelled else { throw CancellationError() }
            try await current.start(deviceID: deviceID) { [weak self, weak current] level in
                guard let current, self?.recorder === current else { return }
                onLevel(level)
            }
            guard recorder === current, !Task.isCancelled else { throw CancellationError() }
        } catch {
            if recorder === current { cancel() }
            throw error
        }
    }

    /// On success the caller owns the temporary WAV and must remove it after use.
    func stop() async throws -> URL {
        guard let current = recorder else { throw SpeechCaptureError.noAudio }
        defer { if recorder === current { recorder = nil } }
        let url = try await current.finish()
        guard recorder === current, !Task.isCancelled else {
            try? FileManager.default.removeItem(at: url)
            throw CancellationError()
        }
        return url
    }

    func cancel() {
        recorder?.cancel()
        recorder = nil
    }
}
