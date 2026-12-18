import Foundation
import XCTest

@testable import Nimblurt

final class ModelRouteTests: XCTestCase {
    func testLocalTextSelectionNeverInventsASpeechModel() {
        var settings = Preferences()
        settings.useOllama("llama3.2:3b", for: .cleanup)
        XCTAssertNil(settings.speech)
        XCTAssertEqual(settings.cleanup?.speechModel, "")
        XCTAssertFalse(settings.providers.contains(where: ModelRole.speech.accepts))
        settings.useOllama("llama3.2:3b", for: .speech)
        XCTAssertNil(settings.speech)
    }

    func testLocalRolesStayIndependentAndCanReset() {
        var settings = Preferences()
        settings.useOllama("gemma4:e2b", for: .speech)
        settings.useOllama("qwen3:4b-instruct", for: .cleanup)
        XCTAssertEqual(settings.providers.count, 1)
        XCTAssertEqual(settings.speech?.speechModel, "gemma4:e2b")
        XCTAssertEqual(settings.cleanup?.model, "qwen3:4b-instruct")
        settings.preferSystemModels()
        XCTAssertNil(settings.speech)
        XCTAssertNil(settings.cleanup)
        XCTAssertEqual(settings.providers.count, 1)
    }

    func testInvalidRoleSelectionHasNoEffect() {
        var settings = Preferences()
        settings.choose(.speech, provider: ProviderKind.llamaCpp.preset())
        settings.choose(.cleanup, provider: ProviderKind.whisperCpp.preset())
        XCTAssertTrue(settings.providers.isEmpty)
    }

    func testManuallyConfiguredLoopbackSpeechRemainsSelectableWithoutDiscovery() {
        var settings = Preferences()
        var manual = ProviderKind.ollama.preset()
        manual.name = "Custom audio"
        manual.model = ""
        manual.speechModel = "my-audio-alias"
        settings.saveConnection(manual)
        let inventories: [[String]] = [[], ["qwen3:4b-instruct"], ["my-audio-alias"]]
        for names in inventories {
            XCTAssertEqual(settings.savedChoices(for: .speech, installed: names), [manual])
            XCTAssertTrue(settings.savedChoices(for: .cleanup, installed: names).isEmpty)
        }
        settings.choose(.speech, provider: manual)
        XCTAssertEqual(settings.speech, manual)
        XCTAssertNil(settings.libraryTag(for: .speech))
    }

    func testLibrarySelectionPreservesManualProfilesAndTheirActiveRoles() throws {
        var settings = Preferences()
        var manual = ProviderKind.ollama.preset()
        manual.name = "Specialized"
        manual.temperature = 0.7
        settings.choose(.speech, provider: manual)
        settings.useOllama("llama3.2:3b", for: .cleanup)
        XCTAssertEqual(settings.speech, manual)
        XCTAssertNotEqual(settings.cleanup?.id, manual.id)
        XCTAssertEqual(settings.libraryTag(for: .cleanup), "llama3.2:3b")
        let data = try JSONEncoder().encode(settings)
        var restored = try JSONDecoder().decode(Preferences.self, from: data)
        restored.useOllama("another-model", for: .cleanup)
        XCTAssertEqual(restored.providers.count, 2)
        XCTAssertEqual(restored.speech, manual)
        XCTAssertEqual(restored.cleanup?.id, settings.cleanup?.id)
        restored.preferSystemModels()
        XCTAssertEqual(restored.provider(manual.id), manual)
        XCTAssertNil(restored.speechID)
        XCTAssertEqual(restored.editor, AppleEditor.available ? .apple : .none)
    }

    func testDiscoveryDeduplicatesOnlyTheLibraryRow() {
        var settings = Preferences()
        let name = "gemma4:e2b"
        var remote = ProviderKind.ollama.preset()
        remote.baseURL = "https://example.org"
        settings.useOllama(name, for: .speech)
        settings.choose(.speech, provider: remote)
        XCTAssertNil(settings.libraryTag(for: .speech))
        XCTAssertEqual(settings.savedChoices(for: .speech, installed: [name]), [remote])
        XCTAssertEqual(settings.savedChoices(for: .speech, installed: []).count, 2)
        settings.useOllama(name, for: .speech)
        XCTAssertEqual(settings.libraryTag(for: .speech), name)
    }

    func testEditingALibraryProfileMakesItIndependent() throws {
        var settings = Preferences()
        settings.useOllama("gemma4:e2b", for: .speech)
        var profile = try XCTUnwrap(settings.speech)
        profile.speechModel = "private-audio-model"
        settings.saveConnection(profile)
        settings.useOllama("gemma4:e4b", for: .speech)
        XCTAssertEqual(settings.provider(profile.id), profile)
        XCTAssertEqual(settings.savedChoices(for: .speech, installed: ["gemma4:e4b"]), [profile])
        let managed = try XCTUnwrap(settings.libraryOllamaID)
        settings.removeProvider(id: managed)
        XCTAssertNil(settings.libraryOllamaID)
        XCTAssertNil(settings.speech)
        XCTAssertEqual(settings.providers, [profile])
    }
}
