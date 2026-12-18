import Foundation
import Speech

struct SpeechLanguage: Identifiable {
    enum Availability: Int {
        case installed, downloadable, dictation, unavailable
    }

    let id: String
    let name: String
    let localName: String
    let asset: String?
    let hasDictation: Bool
    let availability: Availability

    init(_ code: String, asset: String?, installed: Set<String>, legacy: Set<String>) {
        id = Self.code(code)
        name = Self.name(id)
        localName = Locale(identifier: id).localizedString(forIdentifier: id) ?? ""
        self.asset = asset.map(Self.code)
        hasDictation = legacy.contains(id)
        if let asset = self.asset {
            availability = installed.contains(asset) ? .installed : .downloadable
        } else {
            availability = hasDictation ? .dictation : .unavailable
        }
    }

    static func code(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: "-")
    }

    static func name(_ id: String) -> String {
        Locale.current.localizedString(forIdentifier: id) ?? id
    }

    func matches(_ query: String) -> Bool {
        let search = Self.code(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return search.isEmpty || id.localizedStandardContains(search)
            || name.localizedStandardContains(search) || localName.localizedStandardContains(search)
    }

    func selectable(usingProvider: Bool) -> Bool {
        usingProvider || availability == .installed || hasDictation
    }

    /// Reading the catalog doesn't reserve, download or activate any model.
    @concurrent
    static func load(current: String) async -> [SpeechLanguage] {
        let legacy = Set(SFSpeechRecognizer.supportedLocales().map { code($0.identifier) })
        var codes = legacy.union([
            code(current), "en-IN", "hi-IN", "ta-IN", "te-IN", "mr-IN", "bn-IN",
            "ur-PK", "kn-IN", "ml-IN", "gu-IN",
        ])
        var installed = Set<String>()
        var models = [String: String]()
        if #available(macOS 26, *), SpeechTranscriber.isAvailable {
            installed = Set(await SpeechTranscriber.installedLocales.map { code($0.identifier) })
            for locale in await SpeechTranscriber.supportedLocales {
                let id = code(locale.identifier)
                codes.insert(id)
                models[id] = id
            }
            // Use the same equivalent locale as the recognition engine, including
            // system locales or legacy regional variants without an exact match.
            for id in codes where models[id] == nil {
                if Task.isCancelled { return [] }
                if let equivalent = await SpeechTranscriber.supportedLocale(
                    equivalentTo: Locale(identifier: id))
                {
                    models[id] = code(equivalent.identifier)
                }
            }
        }
        // Other providers receive a language hint. Never infer model support
        // from the presence of an ISO language code.
        let represented = Set(codes.compactMap { $0.split(separator: "-").first.map(String.init) })
        for language in Locale.LanguageCode.isoLanguageCodes where language.identifier.count == 2 {
            if !represented.contains(language.identifier) { codes.insert(language.identifier) }
        }
        let selected = code(current)
        return codes.map { SpeechLanguage($0, asset: models[$0], installed: installed, legacy: legacy) }
            .sorted { left, right in
                if left.id == selected || right.id == selected { return right.id != selected }
                if left.availability != right.availability {
                    return left.availability.rawValue < right.availability.rawValue
                }
                return left.name.localizedStandardCompare(right.name) == .orderedAscending
            }
    }
}
