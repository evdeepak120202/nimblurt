import Speech
import SwiftUI

struct LanguageMenu: View {
    @Environment(Library.self) private var library
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "globe")
                Text(SpeechLanguage.name(library.settings.locale)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
            }.padding(.horizontal, 12).frame(height: 32).framedGroup()
        }
        .buttonStyle(.plain)
        .help("Choose a language and manage on-device speech downloads")
        .sheet(isPresented: $showing) {
            LanguageChooser(
                selected: SpeechLanguage.code(library.settings.locale), providerID: library.settings.speechID)
        }
    }
}

private struct LanguageChooser: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State var selected: String
    @State var providerID: UUID?
    @State private var choices: [SpeechLanguage] = []
    @State private var search = ""
    @State private var downloading: String?
    @State private var issue: String?

    private var providers: [Provider] { library.settings.providers.filter(ModelRole.speech.accepts) }
    private var provider: Provider? { providers.first { $0.id == providerID } }
    private var choice: SpeechLanguage? { choices.first { $0.id == selected } }
    private var results: [SpeechLanguage] {
        let list = choices.filter { $0.matches(search) }
        guard providerID != nil else { return list }
        let original = SpeechLanguage.code(library.settings.locale)
        return list.sorted { left, right in
            if left.id == original || right.id == original { return right.id != original }
            return left.name.localizedStandardCompare(right.name) == .orderedAscending
        }
    }

    var body: some View {
        let results = self.results
        VStack(alignment: .leading, spacing: 14) {
            Text("Dictation language").font(.title2.weight(.semibold))
            Picker("Speech provider", selection: $providerID) {
                Text("Apple Speech").tag(nil as UUID?)
                ForEach(providers) { item in
                    Text(item.speechModel.isEmpty ? item.name : "\(item.name) · \(item.speechModel)")
                        .tag(Optional(item.id))
                }
            }.disabled(downloading != nil || providers.isEmpty)
            SearchField(query: $search, prompt: "Search languages, regions or codes")
            Group {
                if choices.isEmpty {
                    ProgressView("Checking languages…")
                } else if results.isEmpty {
                    Text("No matching languages").foregroundStyle(Color.muted)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(results) { language in row(language) }
                        }.padding(5)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).framedGroup()

            if let choice {
                Text(choice.name).fontWeight(.semibold)
                Text(issue ?? detail(choice))
                    .foregroundStyle(issue == nil ? Color.muted : Color.accentInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if downloading != nil {
                    ProgressView().controlSize(.small)
                    Text("Downloading…")
                } else if providerID == nil, let choice, choice.availability == .downloadable {
                    Button("Download", systemImage: "arrow.down.circle") {
                        issue = nil
                        downloading = choice.asset
                    }.help("Download this speech model from Apple")
                }
                Spacer()
                Button(downloading == nil ? "Cancel" : "Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use language") {
                    var settings = library.settings
                    settings.speechID = providerID
                    settings.locale = selected
                    library.settings = settings
                    dismiss()
                }.keyboardShortcut(.defaultAction)
                    .disabled(
                        downloading != nil || choice?.selectable(usingProvider: provider != nil) != true
                            || (providerID != nil && provider == nil))
            }
        }
        .padding(22).frame(width: 495, height: 515).background(Color.paper)
        .task { choices = await SpeechLanguage.load(current: selected) }
        .task(id: downloading) {
            guard let downloading, #available(macOS 26, *) else { return }
            await install(downloading)
        }
        .onChange(of: providerID) { issue = nil }
    }

    private func row(_ item: SpeechLanguage) -> some View {
        Button {
            selected = item.id
            issue = nil
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentInk)
                    .opacity(selected == item.id ? 1 : 0)
                Text(item.name).lineLimit(1)
                Spacer(minLength: 0)
                Group {
                    if providerID != nil {
                        Text(String(item.id.prefix { $0 != "-" }))
                    } else {
                        switch item.availability {
                        case .installed:
                            Label(
                                item.asset == item.id ? "Downloaded" : "Uses \(item.asset ?? item.id)",
                                systemImage: "checkmark.circle")
                        case .downloadable:
                            Label(
                                item.asset == item.id
                                    ? "Download available" : "Download \(item.asset ?? item.id)",
                                systemImage: "arrow.down.circle")
                        case .dictation: Text("Try Dictation")
                        case .unavailable: Text("Unavailable")
                        }
                    }
                }.font(.system(size: 12)).foregroundStyle(Color.muted).fixedSize()
            }
            .padding(.horizontal, 9).frame(height: 32)
            .background(selected == item.id ? Color.selectedRow : .clear, in: .rect(cornerRadius: 7))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(downloading != nil)
            .accessibilityAddTraits(selected == item.id ? .isSelected : [])
    }

    private func detail(_ item: SpeechLanguage) -> String {
        if let provider {
            let host = URL(string: provider.baseURL)?.host ?? provider.name
            return
                "Audio goes to \(host) with a language hint. Language support depends on the selected model."
        }
        let model = SpeechLanguage.name(item.asset ?? item.id)
        switch item.availability {
        case .installed: return "Apple Speech uses the \(model) model installed on this Mac."
        case .downloadable:
            let fallback =
                item.hasDictation ? " You can also try on-device Dictation without downloading." : ""
            return "Download the \(model) model from Apple.\(fallback)"
        case .dictation:
            return
                "This language may work with on-device Dictation. Add it in System Settings → Keyboard → Dictation or choose a different speech provider."
        case .unavailable:
            return providers.isEmpty
                ? "Apple Speech has no model for this language. Add a speech provider in Models or choose another language."
                : "Apple Speech has no model for this language. Select another speech provider above."
        }
    }

    @available(macOS 26, *)
    private func install(_ asset: String) async {
        defer { downloading = nil }
        do {
            guard
                let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: asset))
            else {
                issue = "This speech model is unavailable. Choose a different language or provider."
                return
            }
            let module = SpeechTranscriber(locale: locale, preset: .transcription)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try Task.checkCancellation()
                try await request.downloadAndInstall()
            }
            choices = await SpeechLanguage.load(current: selected)
            if choice?.availability != .installed {
                issue = "The model is still unavailable. Check the download again in a moment."
            }
        } catch is CancellationError {
        } catch {
            issue = "Couldn’t download the model. \(error.localizedDescription)"
        }
    }
}
