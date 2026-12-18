import Foundation

/// Portable JSON excludes internal IDs. Existing triggers always win, even
/// when the collision is between the dictionary and a snippet.
enum PhraseTransfer {
    private struct Record: Codable {
        let kind: String?
        let spoken: String
        let replacement: String
    }

    struct Result {
        var items: [Phrase] = []
        var duplicates = 0
        var invalid = 0
        var summary: String {
            var parts = [items.count == 1 ? "Added 1 entry." : "Added \(items.count) entries."]
            if duplicates > 0 {
                parts.append(duplicates == 1 ? "Skipped 1 duplicate." : "Skipped \(duplicates) duplicates.")
            }
            if invalid > 0 {
                parts.append(
                    invalid == 1
                        ? "Skipped 1 empty or incompatible entry."
                        : "Skipped \(invalid) empty or incompatible entries.")
            }
            return parts.joined(separator: " ")
        }
    }

    static func trigger(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func key(_ value: String) -> String {
        trigger(value).folding(options: .caseInsensitive, locale: nil)
    }

    static func encode(_ items: [Phrase]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(
            items.map {
                Record(kind: $0.kind.rawValue, spoken: $0.spoken, replacement: $0.replacement)
            })
    }

    static func decode(_ data: Data, as kind: Phrase.Kind, existing: [Phrase]) throws -> Result {
        let rows = try JSONDecoder().decode([Record].self, from: data)
        var keys = Set(existing.map { key($0.spoken) })
        var result = Result()
        for row in rows {
            let spoken = trigger(row.spoken)
            let clean = row.replacement.trimmingCharacters(in: .whitespacesAndNewlines)
            guard row.kind == nil || row.kind == kind.rawValue, !spoken.isEmpty, !clean.isEmpty else {
                result.invalid += 1
                continue
            }
            guard keys.insert(key(spoken)).inserted else {
                result.duplicates += 1
                continue
            }
            result.items.append(
                Phrase(kind: kind, spoken: spoken, replacement: kind == .word ? clean : row.replacement))
        }
        return result
    }
}
