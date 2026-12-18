import AVFoundation
import Accelerate

/// Normalize the hardware's native PCM stream to the mono 16 kHz WAV supported
/// by local Whisper servers and the system transcriber, one block at a time.
final class DictationWAV {
    private let url: URL
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var delivered = false

    init() throws {
        url = try AudioWorkspace.newRecording()
        file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ])
    }

    deinit {
        file = nil
        if !delivered { try? FileManager.default.removeItem(at: url) }
    }

    func finish() throws -> URL {
        try flushConverter()
        guard let length = file?.length, length > 0 else { throw SpeechCaptureError.noAudio }
        file = nil  // Flush the WAV header before a different process tries to read it.
        delivered = true
        return url
    }

    /// The converter can retain a partial input block, including the last syllable.
    private func flushConverter() throws {
        guard let converter, let file else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)
        else { throw SpeechCaptureError.format }
        var status: AVAudioConverterOutputStatus
        repeat {
            var error: NSError?
            status = converter.convert(to: buffer, error: &error) { _, state in
                state.pointee = .endOfStream
                return nil
            }
            if let error { throw error }
            guard status != .error else { throw SpeechCaptureError.format }
            if buffer.frameLength > 0 { try file.write(from: buffer) }
        } while status == .haveData
    }

    func append(_ sample: CMSampleBuffer) throws -> Float {
        guard let format = sample.formatDescription,
            format.mediaSubType.rawValue == kAudioFormatLinearPCM,
            sample.numSamples > 0, sample.numSamples <= Int32.max,
            let input = AVAudioPCMBuffer(
                pcmFormat: AVAudioFormat(cmAudioFormatDescription: format),
                frameCapacity: AVAudioFrameCount(sample.numSamples))
        else {
            throw SpeechCaptureError.format
        }
        input.frameLength = input.frameCapacity
        guard
            CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(sample.numSamples), into: input.mutableAudioBufferList
            ) == noErr
        else { throw SpeechCaptureError.format }
        return try append(input)
    }

    func append(_ input: AVAudioPCMBuffer) throws -> Float {
        guard let file, input.format.sampleRate > 0 else { throw SpeechCaptureError.format }
        let target = file.processingFormat
        if converter?.inputFormat != input.format {
            try flushConverter()
            converter = AVAudioConverter(from: input.format, to: target)
            converter?.downmix = true
        }
        let frames = ceil(Double(input.frameLength) * target.sampleRate / input.format.sampleRate)
        guard let converter,
            let output = AVAudioPCMBuffer(
                pcmFormat: target, frameCapacity: AVAudioFrameCount(frames) + 64
            )
        else { throw SpeechCaptureError.format }

        var provided = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if provided {
                state.pointee = .noDataNow
                return nil
            }
            provided = true
            state.pointee = .haveData
            return input
        }
        if let error { throw error }
        guard status != .error else { throw SpeechCaptureError.format }
        guard output.frameLength > 0, let channel = output.floatChannelData?[0] else { return 0 }
        try file.write(from: output)
        let samples = UnsafeBufferPointer(start: channel, count: Int(output.frameLength))
        let decibels = 20 * log10f(max(0.0001, vDSP.rootMeanSquare(samples)))
        return min(1, max(0, (decibels + 60) / 60))
    }
}
