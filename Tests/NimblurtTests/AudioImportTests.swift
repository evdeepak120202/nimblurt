import AVFoundation
import XCTest

@testable import Nimblurt

final class AudioImportTests: XCTestCase {
    private func fixture(_ ext: String, seconds: Int = 1) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).\(ext)")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        if ext == "mp3" {
            // 40 silent MPEG-1 Layer III frames, mono at 44.1 kHz and 128 kbit/s.
            var bytes = Data()
            for _ in 0..<40 {
                bytes.append(contentsOf: [0xff, 0xfb, 0x90, 0xc0])
                bytes.append(Data(count: 413))
            }
            try bytes.write(to: url)
            return url
        }

        let rate = seconds > 1 ? 8_000 : 44_100
        var settings: [String: Any] = [AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
        if ext == "m4a" {
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
        } else {
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 16
            settings[AVLinearPCMIsBigEndianKey] = (ext == "aiff")
        }
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let tone = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(rate)))
        tone.frameLength = tone.frameCapacity
        let samples = try XCTUnwrap(tone.floatChannelData?[0])
        for i in 0..<rate { samples[i] = 0.3 * sinf(Float(i) * 880 * .pi / Float(rate)) }
        for _ in 0..<seconds { try file.write(from: tone) }
        if #available(macOS 15, *) { file.close() }
        return url
    }

    func testSupportedFormatsProduceSeparateMonoWAVWithoutChangingSource() async throws {
        for ext in ["wav", "aiff", "m4a", "mp3"] {
            let input = try fixture(ext)
            let original = try Data(contentsOf: input)
            let output = try await AudioImport.normalize(input)
            defer { try? FileManager.default.removeItem(at: output) }
            XCTAssertNotEqual(input, output)
            XCTAssertEqual(original, try Data(contentsOf: input))
            let audio = try AVAudioFile(forReading: output)
            XCTAssertEqual(audio.fileFormat.sampleRate, 16_000)
            XCTAssertEqual(audio.fileFormat.commonFormat, .pcmFormatInt16)
            XCTAssertEqual(audio.fileFormat.channelCount, 1)
            XCTAssertEqual(audio.length, 16_000, accuracy: 1_500, ext)
        }
    }

    func testPCMImportKeepsLastFrameOnEitherSideOfBlockBoundary() async throws {
        for frames: AVAudioFrameCount in [8191, 8192, 8193, 16_384] {
            let input = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
            defer { try? FileManager.default.removeItem(at: input) }
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            buffer.frameLength = frames
            let samples = try XCTUnwrap(buffer.floatChannelData?[0])
            samples.update(repeating: 0, count: Int(frames))
            samples[Int(frames) - 1] = 0.5
            let fixture = try AVAudioFile(forWriting: input, settings: format.settings)
            try fixture.write(from: buffer)
            if #available(macOS 15, *) { fixture.close() }

            let output = try await AudioImport.normalize(input)
            defer { try? FileManager.default.removeItem(at: output) }
            let audio = try AVAudioFile(forReading: output)
            XCTAssertEqual(audio.length, AVAudioFramePosition(frames))
            guard audio.length > 0 else { return XCTFail("Empty PCM output") }
            audio.framePosition = audio.length - 1
            try audio.read(into: buffer, frameCount: 1)
            XCTAssertEqual(samples[0], 0.5, accuracy: 0.001, "Last sample of \(frames) frames")
        }
    }

    func testTenMinuteLimit() async throws {
        let exact = try fixture("wav", seconds: 600)
        let accepted = try await AudioImport.normalize(exact)
        defer { try? FileManager.default.removeItem(at: accepted) }
        XCTAssertEqual(try AVAudioFile(forReading: accepted).length, 600 * 16_000, accuracy: 1)

        let oversized = try fixture("wav", seconds: 601)
        do {
            let file = try await AudioImport.normalize(oversized)
            try? FileManager.default.removeItem(at: file)
            XCTFail("Accepted a recording longer than ten minutes")
        } catch AudioImport.Failure.tooLong {}
    }

    func testRejectsInvalidAndRemoteSources() async throws {
        let invalid = try fixture("wav")
        try Data("invalid".utf8).write(to: invalid)
        for url in [invalid, try XCTUnwrap(URL(string: "https://example.invalid/speech.wav"))] {
            do {
                let output = try await AudioImport.normalize(url)
                try? FileManager.default.removeItem(at: output)
                XCTFail("Unexpected audio export")
            } catch AudioImport.Failure.unreadable {}
        }
    }

    func testAlreadyCancelledImportDoesNotCreateFile() async throws {
        let input = try fixture("wav")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await AudioImport.normalize(input)
        }
        do {
            let output = try await task.value
            try? FileManager.default.removeItem(at: output)
            XCTFail("Expected cancellation")
        } catch is CancellationError {}
    }
}
