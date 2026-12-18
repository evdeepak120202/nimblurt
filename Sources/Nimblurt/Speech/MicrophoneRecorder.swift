import AVFoundation

/// Serialize session changes across rapid cancels and restarts. Deliver samples
/// separately so a blocking session start or stop can't hold up the audio delegate.
final class MicrophoneRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let control = DispatchQueue(label: "Nimblurt.microphone", qos: .userInitiated)
    private let samples = DispatchQueue(label: "Nimblurt.samples", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private var writer: DictationWAV?
    private var failure: Error?
    private var onLevel: (@MainActor (Float) -> Void)?
    private var lastMeterUpdate: TimeInterval = 0

    func start(deviceID: String, onLevel: @escaping @MainActor (Float) -> Void) async throws {
        try await withCheckedThrowingContinuation { continuation in
            Self.control.async { [self] in
                continuation.resume(
                    with: Result {
                        let mic =
                            deviceID.isEmpty
                            ? AVCaptureDevice.default(for: .audio) : AVCaptureDevice(uniqueID: deviceID)
                        guard let mic, mic.isConnected, mic.hasMediaType(.audio) else {
                            throw SpeechCaptureError.disconnected
                        }
                        let input = try AVCaptureDeviceInput(device: mic)
                        guard session.canAddInput(input) else { throw SpeechCaptureError.disconnected }
                        session.addInput(input)
                        guard session.canAddOutput(output) else { throw SpeechCaptureError.disconnected }
                        session.addOutput(output)
                        writer = try DictationWAV()
                        self.onLevel = onLevel
                        output.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM]
                        output.setSampleBufferDelegate(self, queue: samples)
                        session.startRunning()
                        guard session.isRunning else { throw SpeechCaptureError.disconnected }
                    })
            }
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let writer, failure == nil, sampleBuffer.numSamples > 0 else { return }
        do {
            let level = try writer.append(sampleBuffer)
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastMeterUpdate > 1.0 / 30, let onLevel {
                lastMeterUpdate = now
                DispatchQueue.main.async { onLevel(level) }
            }
        } catch {
            failure = error
        }
    }

    func finish() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            Self.control.async { [self] in
                tearDown()
                defer { writer = nil }
                continuation.resume(
                    with: Result {
                        if let failure { throw failure }
                        guard let writer else { throw SpeechCaptureError.noAudio }
                        return try writer.finish()
                    })
            }
        }
    }

    func cancel() {
        Self.control.async { [self] in
            tearDown()
            writer = nil
        }
    }

    private func tearDown() {
        if session.isRunning { session.stopRunning() }
        output.setSampleBufferDelegate(nil, queue: nil)
        // Wait for pending writes before the control queue closes the file.
        samples.sync { onLevel = nil }
    }
}
