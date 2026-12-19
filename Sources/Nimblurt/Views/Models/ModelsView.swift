import SwiftUI

struct ModelsView: View {
    enum Tab: String, CaseIterable {
        case setup = "My setup"
        case local = "Local models"
        case connections = "Connections"
    }

    @Environment(Library.self) private var library
    @Environment(LocalModels.self) private var models
    @Environment(OllamaService.self) private var ollama
    @Environment(\.appTheme) private var theme
    @State var tab = Tab.setup
    @State private var choosing: ModelRole?
    @State private var testing = false
    @State private var sample = "um could we move the meeting to friday morning"
    @State private var preview: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Models") {
                Picker("Models", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 336)
            }
            ScrollView {
                Group {
                    switch tab {
                    case .setup: setup
                    case .local: OllamaLibrary()
                    case .connections: ConnectionsView()
                    }
                }.padding(.bottom, 12)
            }
            .id(tab)
        }
        .sheet(item: $choosing) { role in
            ModelChooser(role: role) { requested in
                choosing = nil
                tab = requested
            }
        }
        .onChange(of: library.settings) {
            preview = nil
            failure = nil
        }
        .task(id: tab) {
            if tab == .setup,
                ModelRole.allCases.contains(where: { library.settings.libraryTag(for: $0) != nil })
            {
                await models.refresh(waitForStart: ollama.running)
            }
        }
    }

    private var setup: some View {
        @Bindable var library = library
        return VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 0) {
                routeRow(.speech)
                Divider().padding(.leading, 60)
                routeRow(.cleanup)
                if library.settings.editor != .none {
                    Divider().padding(.leading, 60)
                    HStack {
                        Label("Writing style", systemImage: "textformat")
                        Spacer()
                        StylePicker().labelsHidden().fixedSize()
                    }.padding(.horizontal, 21).frame(height: 48)
                    if library.settings.style == .custom {
                        TextField(
                            "Describe how to rewrite your dictation",
                            text: $library.settings.customInstruction, axis: .vertical
                        )
                        .textFieldStyle(.roundedBorder).lineLimit(2...5).padding([.horizontal, .bottom])
                    }
                }
            }.framedGroup()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: library.settings.routing == "Remote server" ? "network" : "lock")
                Text(routingNote).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if library.settings.speechID != nil
                    || library.settings.editor != (AppleEditor.available ? .apple : .none)
                    || library.settings.style != .natural
                {
                    Button("Use Apple defaults") { library.settings.preferSystemModels() }
                        .buttonStyle(.borderless).foregroundStyle(Color.accentInk)
                }
            }.foregroundStyle(Color.muted)
            if library.settings.editor != .none {
                previewPane
            } else {
                Text("With cleanup off, your dictionary, snippets and spoken line breaks still work.")
                    .foregroundStyle(Color.muted)
            }
        }
    }

    private func routeRow(_ role: ModelRole) -> some View {
        let provider = library.settings.route(role)
        let current = library.settings.currentModel(role)
        let localTag = library.settings.libraryTag(for: role)
        let offline = localTag != nil && !models.loading && !models.connected
        let missing =
            !models.loading && models.connected && localTag.map { !models.installed.contains($0) } == true
        return HStack(spacing: 16) {
            Image(systemName: role.icon).font(.system(size: 20, weight: .medium))
                .frame(width: 25).foregroundStyle(Color.accentInk)
            VStack(alignment: .leading, spacing: 5) {
                Text(role.rawValue).font(.system(size: 13)).foregroundStyle(Color.muted)
                Text(current).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                if let provider {
                    let detail = "\(provider.name) · \(provider.isLocal ? "Local server" : "Remote server")"
                    Text(offline ? "Ollama is unavailable" : missing ? "Model not installed" : detail)
                        .font(.callout).foregroundStyle(offline || missing ? Color.accentInk : Color.muted)
                }
            }
            Spacer(minLength: 8)
            if offline || missing { Button("Open local models") { tab = .local } }
            Button("Change…") { choosing = role }.accessibilityLabel("Change \(role.rawValue)")
        }.padding(.horizontal, 20).padding(.vertical, 16)
    }

    private var routingNote: String {
        let settings = library.settings
        var details: [String] = []
        if let provider = settings.speech {
            details.append("Audio and dictionary hints go to \(host(provider)).")
        }
        if let provider = settings.cleanup {
            details.append("Transcripts go to \(host(provider)).")
        }
        return details.isEmpty
            ? "Speech and text stay on this Mac. No API key needed." : details.joined(separator: " ")
    }

    private func host(_ provider: Provider) -> String {
        URL(string: provider.baseURL)?.host() ?? provider.name
    }

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            HStack {
                Text("Try text cleanup").font(.system(size: 17, weight: .semibold))
                Spacer()
                if testing { ProgressView().controlSize(.small) }
                Button("Run sample", systemImage: "play.fill", action: test)
                    .buttonStyle(ActionStyle(compact: true))
                    .disabled(testing || sample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(.top, 6)
            TextField("Type a sample sentence", text: $sample, axis: .vertical)
                .textFieldStyle(.plain).lineLimit(2...5).padding(14).framedGroup()
                .onChange(of: sample) {
                    preview = nil
                    failure = nil
                }
            if let failure { Notice(message: failure) { self.failure = nil } }
            if let preview {
                HStack {
                    Text(preview).textSelection(.enabled)
                    Spacer()
                    CopyButton(text: preview)
                }.padding(14).background(
                    theme == .glass ? Color.accentColor.opacity(0.12) : Color.selectedRow,
                    in: .rect(cornerRadius: 10))
            } else {
                Text(
                    "Runs once with \(library.settings.currentModel(.cleanup)). The sample stays out of History."
                )
                .font(.callout).foregroundStyle(Color.muted)
            }
        }
    }

    private func test() {
        let original = library.settings
        let input = sample
        var settings = original
        settings.phrases = []
        testing = true
        preview = nil
        failure = nil
        Task {
            defer { testing = false }
            do {
                let reply = try await DictationEngine(settings: settings).process(input)
                guard input == sample, original == library.settings else { return }
                failure = reply.warning
                preview = reply.text
            } catch { failure = error.localizedDescription }
        }
    }
}
