import Speech
import XCTest

@testable import Nimblurt

final class SpeechLanguageTests: XCTestCase {
    func testEquivalentLocaleAndSearch() {
        let item = SpeechLanguage("en_PH", asset: "en_IE", installed: ["en-IE"], legacy: [])
        XCTAssertEqual(item.id, "en-PH")
        XCTAssertEqual(item.asset, "en-IE")
        XCTAssertEqual(item.availability, .installed)
        XCTAssertTrue(item.matches(" EN_ph "))
        XCTAssertTrue(item.matches(item.localName))
        XCTAssertFalse(item.matches("no-such-language"))
        XCTAssertTrue(item.selectable(usingProvider: false))
    }

    func testMissingAssetDoesNotBlockLegacyDictationOrProvider() {
        let downloadable = SpeechLanguage("hi-IN", asset: "hi_IN", installed: [], legacy: ["hi-IN"])
        XCTAssertEqual(downloadable.availability, .downloadable)
        XCTAssertTrue(downloadable.selectable(usingProvider: false))
        let pending = SpeechLanguage("ta-IN", asset: "ta_IN", installed: [], legacy: [])
        XCTAssertFalse(pending.selectable(usingProvider: false))
        XCTAssertTrue(pending.selectable(usingProvider: true))
        let older = SpeechLanguage("fr-CA", asset: nil, installed: [], legacy: ["fr-CA"])
        XCTAssertEqual(older.availability, .dictation)
        let missing = SpeechLanguage("sw", asset: nil, installed: [], legacy: [])
        XCTAssertEqual(missing.availability, .unavailable)
        XCTAssertFalse(missing.selectable(usingProvider: false))
        XCTAssertTrue(missing.selectable(usingProvider: true))
    }

    func testCatalogReadsInstalledLocalesWithoutDownloads() async {
        let choices = await SpeechLanguage.load(current: "en_IN")
        XCTAssertEqual(choices.first?.id, "en-IN")
        XCTAssertEqual(Set(choices.map(\.id)).count, choices.count)
        if #available(macOS 26, *), SpeechTranscriber.isAvailable {
            let installed = Set(
                await SpeechTranscriber.installedLocales.map { SpeechLanguage.code($0.identifier) })
            for item in choices where item.availability == .installed {
                XCTAssertTrue(installed.contains(item.asset ?? ""))
            }
        }
    }
}
