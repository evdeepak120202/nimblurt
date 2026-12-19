import SwiftUI
import UniformTypeIdentifiers

struct SearchField: View {
    @Binding var query: String
    var prompt = "Search"
    @Environment(\.appTheme) private var theme
    @FocusState private var focused: Bool

    var body: some View {
        let field = HStack {
            Button("Find", systemImage: "magnifyingglass") { focused = true }
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .foregroundStyle(theme == .glass ? Color.secondary : Color.muted)
                .keyboardShortcut("f")
            TextField(prompt, text: $query).textFieldStyle(.plain).focused($focused)
                .onExitCommand {
                    query = ""
                    focused = false
                }
            if !query.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain)
            }
        }.padding(11)
        if theme == .glass {
            field.appGlass(cornerRadius: 19)
                .overlay {
                    if focused {
                        Capsule().strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
        } else {
            field.framedGroup()
        }
    }
}

@MainActor
enum LibraryFilePanel {
    static func save(_ data: Data, named name: String, type: UTType) throws {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try data.write(to: url, options: .atomic)
    }
}

struct HistoryView: View {
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var session
    @State private var query = ""
    @State private var period: HistoryExport.Period = .all
    @State private var source: String?
    @State private var clearing = false
    @State private var deleting: Entry?
    @State private var originals: Set<UUID> = []
    @State private var issue: String?

    private var sources: [String] { Set(library.history.map(\.source)).sorted() }

    var body: some View {
        let selection = HistoryExport(
            library.history, query: query, period: period, source: source, originals: originals)
        VStack(alignment: .leading, spacing: 17) {
            PageHeader("History") {
                Menu("Export", systemImage: "square.and.arrow.up") {
                    Button("Plain text…") { export(selection, as: .plain) }
                    Button("Markdown…") { export(selection, as: .markdown) }
                }.fixedSize().disabled(selection.entries.isEmpty)
                    .help("Export the transcripts shown, including any originals you selected.")
                Button("Clear history", role: .destructive) { clearing = true }
                    .buttonStyle(.plain).foregroundStyle(Color.muted)
                    .disabled(library.history.isEmpty)
                    .confirmationDialog(
                        "Delete all saved transcripts, including hidden results?", isPresented: $clearing,
                        titleVisibility: .visible
                    ) {
                        Button("Delete all transcripts", role: .destructive) {
                            library.clear()
                            session.forget()
                            originals.removeAll()
                            resetFilters()
                        }
                    }
            }
            HStack(spacing: 12) {
                SearchField(query: $query, prompt: "Search transcripts")
                Picker("Date range", selection: $period) {
                    ForEach(HistoryExport.Period.allCases, id: \.self) { item in Text(item.rawValue).tag(item)
                    }
                }.labelsHidden().fixedSize()
                if sources.count > 1 {
                    Picker("Speech provider", selection: $source) {
                        Text("All providers").tag(nil as String?)
                        ForEach(sources, id: \.self) { name in Text(name).tag(Optional(name)) }
                    }.labelsHidden().frame(maxWidth: 155)
                }
            }
            if let issue { Notice(message: issue) { self.issue = nil } }
            if selection.entries.isEmpty {
                emptyState
            } else {
                HStack(spacing: 18) {
                    let count = selection.entries.count
                    let words = selection.wordCount
                    Label(
                        count == 1 ? "1 transcript" : "\(count.formatted()) transcripts",
                        systemImage: "text.alignleft")
                    Text(words == 1 ? "1 word" : "\(words.formatted()) words")
                    Label(HistoryExport.time(selection.duration), systemImage: "clock").monospacedDigit()
                }.foregroundStyle(Color.muted)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(selection.days, id: \.date) { group in
                            Text(dayName(group.date)).font(.system(size: 16, weight: .semibold))
                                .padding(.top, 8).padding(.bottom, 6)
                            ForEach(group.entries) { entry in
                                row(entry, text: selection.text(for: entry))
                                Divider()
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: sources) {
            if let source, !sources.contains(source) { self.source = nil }
        }
        .alert(
            "Delete this transcript?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { item in
            Button("Delete", role: .destructive) {
                library.delete(item.id)
                session.forget(item.id)
                originals.remove(item.id)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var emptyState: some View {
        let empty = library.history.isEmpty
        return VStack(spacing: 11) {
            Image(systemName: empty ? "clock.arrow.circlepath" : "magnifyingglass")
                .font(.system(size: 29)).foregroundStyle(Color.accentInk).padding(.bottom, 5)
            Text(empty ? "No saved transcripts" : "No matching transcripts").font(.headline)
            if empty {
                Text(
                    library.settings.keepHistory
                        ? "Record or import audio in Dictation to start your history."
                        : "Turn on transcript history in Settings to save new recordings as text."
                )
                .foregroundStyle(Color.muted)
            } else {
                Button("Clear search and filters", action: resetFilters)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func resetFilters() {
        query = ""
        period = .all
        source = nil
    }

    private func dayName(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(date: .long, time: .omitted)
    }

    private func row(_ entry: Entry, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(entry.date.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                Text(entry.source).lineLimit(1)
                Text(HistoryExport.time(entry.duration)).monospacedDigit()
                Spacer()
                if entry.raw != entry.text {
                    Toggle(
                        "Original",
                        isOn: Binding(
                            get: { originals.contains(entry.id) },
                            set: { raw in
                                if raw { originals.insert(entry.id) } else { originals.remove(entry.id) }
                            })
                    ).toggleStyle(.checkbox).fixedSize()
                }
                CopyButton(text: text).fixedSize()
                Button("Delete transcript", systemImage: "trash") { deleting = entry }.labelStyle(.iconOnly)
            }
            .foregroundStyle(Color.muted).font(.system(size: 12)).buttonStyle(.plain)
            Text(text).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 16).padding(.horizontal, 3)
    }

    private func export(_ selection: HistoryExport, as format: HistoryExport.Format) {
        let markdown = format == .markdown
        let type = markdown ? (UTType(filenameExtension: "md") ?? .plainText) : .plainText
        do {
            try LibraryFilePanel.save(
                selection.data(format), named: "Nimblurt history." + (markdown ? "md" : "txt"), type: type)
        } catch { issue = "Couldn’t export your history. \(error.localizedDescription)" }
    }
}
