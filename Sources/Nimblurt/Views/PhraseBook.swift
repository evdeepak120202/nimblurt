import SwiftUI
import UniformTypeIdentifiers

struct PhraseBook: View {
    let kind: Phrase.Kind
    @Environment(Library.self) private var library
    @State private var editing: Phrase?
    @State private var query = ""
    @State private var issue: String?
    @State private var summary: String?

    private var isWord: Bool { kind == .word }
    private var entries: [Phrase] {
        library.settings.phrases.filter { $0.kind == kind }
            .sorted { $0.spoken.localizedStandardCompare($1.spoken) == .orderedAscending }
    }

    var body: some View {
        let all = entries
        let results = all.filter {
            query.isEmpty || $0.spoken.localizedStandardContains(query)
                || $0.replacement.localizedStandardContains(query)
        }
        VStack(alignment: .leading, spacing: 17) {
            PageHeader(isWord ? "Dictionary" : "Snippets") {
                Button("Import", systemImage: "square.and.arrow.down", action: importJSON)
                    .buttonStyle(.plain).foregroundStyle(Color.muted)
                    .help("Import entries from JSON. Existing phrases stay unchanged.")
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Export", systemImage: "square.and.arrow.up") { exportJSON(all) }
                    .buttonStyle(.plain).foregroundStyle(Color.muted).disabled(all.isEmpty)
                    .help(isWord ? "Save all dictionary entries as JSON" : "Save all snippets as JSON")
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button(isWord ? "Add word" : "Add snippet", systemImage: "plus") {
                    editing = Phrase(kind: kind, spoken: "", replacement: "")
                }.buttonStyle(ActionStyle(compact: true)).keyboardShortcut("n")
            }
            Text(
                isWord
                    ? "Give names and technical terms a consistent spelling, even when speech recognition gets them wrong."
                    : "Turn a short spoken phrase into reusable text. Snippet contents stay out of cleanup requests."
            )
            .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)

            if let issue { Notice(message: issue) { self.issue = nil } }
            if let summary {
                HStack {
                    Label(summary, systemImage: "checkmark.circle")
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { self.summary = nil }
                        .labelStyle(.iconOnly).buttonStyle(.plain)
                }.foregroundStyle(Color.muted)
            }
            if all.isEmpty {
                example
            } else {
                HStack(spacing: 14) {
                    SearchField(
                        query: $query,
                        prompt: isWord ? "Search words and spellings" : "Search phrases and snippets")
                    Text(results.count == 1 ? "1 entry" : "\(results.count) entries").foregroundStyle(
                        Color.muted)
                }
                if results.isEmpty {
                    VStack(spacing: 12) {
                        Text("No matches").font(.headline)
                        Button("Clear search") { query = "" }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(results) { item in
                                row(item)
                                Divider()
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $editing) { phrase in
            PhraseEditor(phrase: phrase) {
                query = ""
                summary = nil
            }
        }
    }

    private var example: some View {
        let item = Phrase(
            kind: kind, spoken: isWord ? "swift you eye" : "my closing",
            replacement: isWord ? "SwiftUI" : "Thank you for your time.\nBest regards,")
        return VStack(spacing: 16) {
            Image(systemName: isWord ? "book.closed" : "text.quote")
                .font(.system(size: 30, weight: .medium)).foregroundStyle(Color.accentInk)
            Text(isWord ? "Add your first word" : "Create your first snippet").font(
                .system(size: 17, weight: .semibold))
            PhrasePreview(phrase: item).frame(maxWidth: 440)
            Button("Edit this example") { editing = item }
                .buttonStyle(.plain).fontWeight(.medium).foregroundStyle(Color.accentInk)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ item: Phrase) -> some View {
        HStack(spacing: 14) {
            Button {
                editing = item
            } label: {
                HStack(spacing: 14) {
                    Text(item.spoken).fontWeight(.medium).frame(width: 165, alignment: .leading)
                    Image(systemName: "arrow.right").foregroundStyle(Color.muted)
                    Text(item.replacement).foregroundStyle(Color.muted).lineLimit(3)
                    Spacer(minLength: 0)
                    Image(systemName: "pencil").foregroundStyle(Color.muted)
                }.padding(.vertical, 16).contentShape(Rectangle())
            }.buttonStyle(.plain).help(isWord ? "Edit word" : "Edit snippet")
            if !isWord { CopyButton(text: item.replacement) }
        }.padding(.horizontal, 5)
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message =
            "Choose a JSON array of entries with spoken and replacement fields. Existing phrases will be kept."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        issue = nil
        summary = nil
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let result = try PhraseTransfer.decode(data, as: kind, existing: library.settings.phrases)
            if !result.items.isEmpty {
                library.settings.phrases.append(contentsOf: result.items)
                query = ""
            }
            if result.items.isEmpty {
                issue =
                    result.invalid + result.duplicates == 0 ? "The file contains no entries." : result.summary
            } else {
                summary = result.summary
            }
        } catch is DecodingError {
            issue =
                "Use a JSON array of objects with “spoken” and “replacement” text fields. Export an entry for an example."
        } catch { issue = "Couldn’t open the file. \(error.localizedDescription)" }
    }

    private func exportJSON(_ items: [Phrase]) {
        do {
            try LibraryFilePanel.save(
                PhraseTransfer.encode(items), named: isWord ? "Dictionary.json" : "Snippets.json", type: .json
            )
        } catch { issue = "Couldn’t save the file. \(error.localizedDescription)" }
    }
}

private struct PhrasePreview: View {
    let phrase: Phrase
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            column("You say", value: phrase.spoken)
            Image(systemName: "arrow.right").foregroundStyle(Color.muted)
            column(phrase.kind == .word ? "Spelling" : "Inserted text", value: phrase.replacement)
        }.padding(15).background(
            theme == .glass ? Color(nsColor: .controlBackgroundColor) : Color.rail,
            in: .rect(cornerRadius: 11))
    }

    private func column(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 12)).foregroundStyle(Color.muted)
            Text(value.isEmpty ? "—" : value).lineLimit(3).fontWeight(.medium)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PhraseEditor: View {
    @State var phrase: Phrase
    let changed: () -> Void
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @FocusState private var focus: Field?
    private enum Field { case spoken, replacement }

    private var isWord: Bool { phrase.kind == .word }
    private var candidate: Phrase {
        var item = phrase
        item.spoken = PhraseTransfer.trigger(item.spoken)
        if isWord { item.replacement = item.replacement.trimmingCharacters(in: .whitespacesAndNewlines) }
        return item
    }

    var body: some View {
        let item = candidate
        let trigger = PhraseTransfer.key(item.spoken)
        let duplicate = library.settings.phrases.contains {
            $0.id != phrase.id && PhraseTransfer.key($0.spoken) == trigger
        }
        let exists = library.settings.phrases.contains { $0.id == phrase.id }
        let valid =
            !duplicate && !item.spoken.isEmpty
            && !item.replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: 12) {
            Text(isWord ? "Dictionary entry" : "Snippet").font(.title2.weight(.semibold))
            Text("When I say").fontWeight(.medium)
            TextField("Spoken phrase", text: $phrase.spoken)
                .focused($focus, equals: .spoken).onSubmit { focus = .replacement }
            if duplicate {
                Text("This phrase is already in your dictionary or snippets.").foregroundStyle(
                    Color.accentInk)
            }
            Text(isWord ? "Preferred spelling" : "Insert this text").fontWeight(.medium)
            if isWord {
                TextField("Spelling", text: $phrase.replacement).focused($focus, equals: .replacement)
                    .onSubmit { if valid { save(item) } }
            } else {
                TextEditor(text: $phrase.replacement).font(.body).frame(height: 99)
                    .focused($focus, equals: .replacement)
                    .padding(6).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.stroke))
            }
            PhrasePreview(phrase: item)
            HStack {
                if exists {
                    Button("Delete", role: .destructive) { deleting = true }
                        .confirmationDialog(
                            "Delete this phrase?", isPresented: $deleting, titleVisibility: .visible
                        ) {
                            Button("Delete", role: .destructive) {
                                library.settings.phrases.removeAll { $0.id == phrase.id }
                                changed()
                                dismiss()
                            }
                        }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(item) }.keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent).disabled(!valid).help("Save with ⌘Return")
            }.padding(.top, 6)
        }.padding(24).frame(width: 470).appSheetBackground()
            .onAppear { focus = .spoken }
    }

    private func save(_ item: Phrase) {
        if let index = library.settings.phrases.firstIndex(where: { $0.id == item.id }) {
            library.settings.phrases[index] = item
        } else {
            library.settings.phrases.append(item)
        }
        changed()
        dismiss()
    }
}
