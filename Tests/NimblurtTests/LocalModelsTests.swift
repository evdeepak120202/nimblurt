import XCTest

@testable import Nimblurt

@MainActor
final class LocalModelsTests: XCTestCase {
    func testSuggestedModelsSeparateSpeechAndText() {
        XCTAssertEqual(
            LocalModelOption.suggested.map(\.id), ["qwen3:4b-instruct", "llama3.2:3b", "gemma4:e2b"])
        XCTAssertEqual(LocalModelOption.suggested.filter(\.canTranscribe).map(\.id), ["gemma4:e2b"])
        XCTAssertTrue(LocalModelOption.supportsSpeech("gemma4:e4b"))
        XCTAssertFalse(LocalModelOption.supportsSpeech("gemma4:e2b-cloud"))
        XCTAssertFalse(LocalModelOption.supportsSpeech("gemma4:31b"))
    }

    func testStartupRetriesAndSupersededDiscoveryCannotPublishStaleResults() async throws {
        var requests = 0
        var active = 0
        let models = LocalModels(discover: {
            requests += 1
            active += 1
            defer { active -= 1 }
            XCTAssertEqual(active, 1)
            if requests == 1 {
                try? await Task.sleep(for: .seconds(5))
                return ["stale"]
            }
            guard requests == 3 else { throw ProviderError("Offline") }
            return ["installed"]
        })
        let first = Task { await models.refresh() }
        try await waitUntil { requests == 1 }
        await models.refresh(waitForStart: true)
        await first.value
        XCTAssertEqual(models.installed, ["installed"])
        XCTAssertTrue(models.connected)
        XCTAssertFalse(models.loading)
        XCTAssertNil(models.issue)
        await models.refresh()
        XCTAssertFalse(models.connected)
        XCTAssertTrue(models.installed.isEmpty)
    }

    func testDownloadSurvivesRefreshAndUpdatesInstalledModels() async throws {
        let tag = "llama3.2:3b"
        var downloads = 0
        var scans = 0
        let models = LocalModels(
            discover: {
                scans += 1
                return [tag]
            },
            pull: { requested, progress in
                XCTAssertEqual(requested, tag)
                downloads += 1
                progress("Halfway")
                await Task.yield()
            })
        models.download(tag)
        models.download("gemma4:e2b")
        await models.refresh()
        try await waitUntil { models.downloading == nil && !models.loading }
        XCTAssertEqual(scans, 1)
        XCTAssertEqual(downloads, 1)
        XCTAssertEqual(models.installed, [tag])
        XCTAssertNil(models.progress)
        XCTAssertNil(models.issue)
    }

    func testCancellationClearsProgressAndPreservesNewerFailure() async throws {
        let models = LocalModels(
            discover: {
                XCTFail("Unexpected discovery")
                return []
            },
            pull: { tag, progress in
                guard tag == "llama3.2:3b" else { throw ProviderError("No disk space") }
                progress("Halfway")
                try? await Task.sleep(for: .seconds(5))
                progress("Stale")
            })
        models.download("llama3.2:3b")
        try await waitUntil { models.progress == "Halfway" }
        models.cancelDownload()
        XCTAssertNil(models.downloading)
        XCTAssertNil(models.progress)
        XCTAssertNil(models.issue)
        models.download("gemma4:e2b")
        try await waitUntil { models.downloading == nil }
        XCTAssertEqual(models.issue, "No disk space")
        XCTAssertNil(models.progress)
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !predicate() {
            guard .now < deadline else { throw ProviderError("Timed out waiting for model state") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
