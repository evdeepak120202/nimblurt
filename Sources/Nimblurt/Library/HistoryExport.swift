import Foundation

/// The list, totals and exported file share the same selection and text versions.
struct HistoryExport {
    enum Period: String, CaseIterable {
        case all = "All dates"
        case today = "Today"
        case week = "Last 7 days"
        case month = "Last 30 days"

        func start(at now: Date, in calendar: Calendar) -> Date? {
            let offset: Int
            switch self {
            case .all: return nil
            case .today: offset = 0
            case .week: offset = -6
            case .month: offset = -29
            }
            return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))
        }
    }

    enum Format { case plain, markdown }

    let entries: [Entry]
    let days: [(date: Date, entries: [Entry])]
    let originals: Set<UUID>

    init(
        _ history: [Entry], query: String = "", period: Period = .all, source: String? = nil,
        originals: Set<UUID> = [], now: Date = .now, calendar: Calendar = .current
    ) {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let start = period.start(at: now, in: calendar)
        self.originals = originals
        entries = history.filter { entry in
            if let source, entry.source != source { return false }
            if let start, entry.date < start { return false }
            return search.isEmpty || entry.text.localizedStandardContains(search)
                || entry.raw.localizedStandardContains(search)
                || entry.source.localizedStandardContains(search)
        }.sorted { $0.date > $1.date }
        days = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
            .map { (date: $0.key, entries: $0.value) }.sorted { $0.date > $1.date }
    }

    func text(for entry: Entry) -> String { originals.contains(entry.id) ? entry.raw : entry.text }

    var wordCount: Int {
        var count = 0
        for entry in entries {
            let value = text(for: entry)
            value.enumerateSubstrings(in: value.startIndex..., options: [.byWords, .substringNotRequired]) {
                _, _, _, _ in count += 1
            }
        }
        return count
    }

    var duration: TimeInterval { entries.reduce(0) { $0 + max(0, $1.duration) } }

    static func time(_ seconds: TimeInterval) -> String {
        let value = Duration.seconds(max(0, seconds))
        if seconds >= 3600 { return value.formatted(.time(pattern: .hourMinuteSecond)) }
        return value.formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1)))
    }

    func data(_ format: Format) -> Data {
        let sections = entries.map { entry in
            let date = entry.date.formatted(date: .long, time: .shortened)
            let source = entry.source.components(separatedBy: .newlines).joined(separator: " ")
            let metadata = "\(source) · \(Self.time(entry.duration))"
            let transcript = text(for: entry)
            switch format {
            case .plain: return "\(date) · \(metadata)\n\(transcript)"
            case .markdown:
                // Indent literal speech so links, raw HTML and headings stay inert.
                let literal = transcript.replacingOccurrences(of: "\r\n", with: "\n")
                    .replacingOccurrences(of: "\r", with: "\n")
                    .components(separatedBy: "\n").map { "    " + $0 }.joined(separator: "\n")
                return "## \(date)\n\n    \(metadata)\n\n\(literal)"
            }
        }
        return Data((sections.joined(separator: "\n\n") + "\n").utf8)
    }
}
