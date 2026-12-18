import AVFoundation
import XCTest

@testable import Nimblurt

final class SpeechTests: XCTestCase {
    func testConvertsMicrophoneRatesAndKeepsTheFinalPartialBuffer() throws {
        for (rate, channels) in [(48000, 2), (44100, 1), (22050, 1), (16000, 1), (8000, 1)] {
            let writer = try DictationWAV()
            let format = try XCTUnwrap(
                AVAudioFormat(
                    standardFormatWithSampleRate: Double(rate), channels: AVAudioChannelCount(channels)
                ))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
            let samples = try XCTUnwrap(buffer.floatChannelData)
            var maxLevel: Float = 0
            for start in stride(from: 0, to: rate, by: 512) {
                let count = min(512, rate - start)
                buffer.frameLength = AVAudioFrameCount(count)
                for i in 0..<count {
                    let tone = 0.5 * sinf(Float(start + i) * 440 * 2 * .pi / Float(rate))
                    for channel in 0..<channels { samples[channel][i] = tone }
                }
                let level = try writer.append(buffer)
                XCTAssertTrue((0...1).contains(level))
                maxLevel = max(level, maxLevel)
            }
            let url = try writer.finish()
            defer { try? FileManager.default.removeItem(at: url) }
            let audio = try AVAudioFile(forReading: url)
            XCTAssertGreaterThan(maxLevel, 0.5)
            XCTAssertEqual(audio.fileFormat.commonFormat, .pcmFormatInt16)
            XCTAssertEqual(audio.fileFormat.sampleRate, 16_000)
            XCTAssertEqual(audio.fileFormat.channelCount, 1)
            XCTAssertEqual(audio.length, 16_000, accuracy: 1, "Input sample rate \(rate)")
            XCTAssertThrowsError(try writer.finish())
        }
    }

    func testEmptyRecordingHasNoUsableFile() throws {
        let writer = try DictationWAV()
        XCTAssertThrowsError(try writer.finish())
    }

    @MainActor
    func testStopWithoutStartingDoesNotPromptForPermission() async throws {
        let capture = SpeechCapture()
        capture.cancel()
        do {
            _ = try await capture.stop()
            XCTFail("An idle recorder should have no audio")
        } catch SpeechCaptureError.noAudio {}
    }
}
