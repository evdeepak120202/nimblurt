import SwiftUI

struct OllamaLibrary: View {
    @Environment(Library.self) private var library
    @Environment(OllamaService.self) private var runtime
    @Environment(LocalModels.self) private var models
    @AppStorage("startLocalServer") private var startLocalServer = false
    @State private var showStopConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "desktopcomputer").font(.title2).foregroundStyle(Color.accentInk)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ollama").font(.system(size: 16, weight: .semibold))
                        Text(state).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    if models.loading { ProgressView().controlSize(.small) }
                    Button("Refresh", systemImage: "arrow.clockwise") { rescan() }
                        .labelStyle(.iconOnly).disabled(models.loading || models.downloading != nil)
                    if runtime.running {
                        Button("Stop") { showStopConfirmation = true }
                            .disabled(models.downloading != nil)
                            .confirmationDialog("Stop Ollama?", isPresented: $showStopConfirmation) {
                                Button("Stop Ollama", role: .destructive) { runtime.stop() }
                            } message: {
                                Text("Ollama models will be unavailable until you start the server again.")
                            }
                    } else if !models.connected && runtime.installed {
                        Button("Start Ollama") { runtime.start() }.buttonStyle(ActionStyle(compact: true))
                            .disabled(models.loading)
                    }
                }
                if runtime.installed {
                    Toggle("Start Ollama when I open the app", isOn: $startLocalServer)
                        .toggleStyle(.checkbox).foregroundStyle(Color.muted)
                } else if !models.connected {
                    Link("Get Ollama for Mac", destination: URL(string: "https://ollama.com/download/mac")!)
                }
            }.padding(17).framedGroup()
            if let issue = runtime.issue { Notice(message: issue) { runtime.issue = nil } }
            if let issue = models.issue { Notice(message: issue) { models.issue = nil } }
            if models.connected {
                Text("Installed").font(.system(size: 17, weight: .semibold))
                if models.installed.isEmpty {
                    Text("Choose a download below to add your first model.").foregroundStyle(Color.muted)
                }
                ForEach(models.installed, id: \.self) { name in installedRow(name) }
            }
            let available = LocalModelOption.suggested.filter { !models.installed.contains($0.id) }
            if !available.isEmpty {
                Text("Suggested downloads").font(.system(size: 17, weight: .semibold)).padding(.top, 4)
                VStack(spacing: 0) {
                    ForEach(available) { option in
                        if option.id != available.first?.id { Divider() }
                        downloadRow(option)
                    }
                }.framedGroup()
                Text(
                    "Downloads go to the shared Ollama folder. Sizes are approximate. Apple Speech works without Ollama."
                )
                .font(.callout).foregroundStyle(Color.muted)
            }
        }
        .task(id: runtime.running) { await models.refresh(waitForStart: runtime.running) }
    }

    private var state: String {
        if models.loading { return "Checking this Mac…" }
        if models.connected { return "Connected on this Mac" }
        if runtime.installed { return "Start the server to see installed models." }
        return "Install or start Ollama to use these models."
    }

    private func rescan() {
        Task { await models.refresh(waitForStart: runtime.running) }
    }

    private func installedRow(_ name: String) -> some View {
        let option = LocalModelOption.suggested.first { $0.id == name }
        return HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                Text(option?.title ?? name).lineLimit(1).truncationMode(.middle).fontWeight(.semibold)
                Text(LocalModelOption.supportsSpeech(name) ? "Speech and cleanup" : "Text cleanup")
                    .font(.callout).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if LocalModelOption.supportsSpeech(name) { choose(name, role: .speech) }
            choose(name, role: .cleanup)
        }.padding(16).framedGroup()
    }

    @ViewBuilder private func choose(_ name: String, role: ModelRole) -> some View {
        if library.settings.libraryTag(for: role) == name {
            Label(role == .speech ? "Speech" : "Cleanup", systemImage: "checkmark")
                .fontWeight(.medium).foregroundStyle(Color.accentInk)
        } else {
            Button(role == .speech ? "Use for speech" : "Use for cleanup") {
                library.settings.useOllama(name, for: role)
            }
        }
    }

    private func downloadRow(_ option: LocalModelOption) -> some View {
        let downloading = models.downloading == option.id
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(option.title).fontWeight(.medium)
                Text(
                    downloading
                        ? models.progress ?? "Starting…"
                        : option.canTranscribe ? "Speech and cleanup" : "Text cleanup"
                )
                .font(.callout).foregroundStyle(Color.muted)
            }
            Spacer()
            if downloading {
                ProgressView().controlSize(.small)
                Button("Cancel") { models.cancelDownload() }
            } else {
                Button("Download \(option.size)", systemImage: "arrow.down.circle") {
                    models.download(option.id)
                }
                .disabled(!models.connected || models.downloading != nil)
                .help(models.connected ? "Download \(option.title)" : "Start Ollama first")
            }
        }.padding(15)
    }
}
