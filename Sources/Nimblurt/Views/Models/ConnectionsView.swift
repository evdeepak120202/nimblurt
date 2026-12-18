import SwiftUI

struct ConnectionsView: View {
    @Environment(Library.self) private var library
    @State private var editing: Provider?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !library.settings.providers.isEmpty {
                Text("Saved connections").font(.system(size: 17, weight: .semibold))
                VStack(spacing: 0) {
                    ForEach(library.settings.providers) { profile in
                        if profile.id != library.settings.providers.first?.id { Divider() }
                        Button {
                            editing = profile
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: profile.isLocal ? "desktopcomputer" : "network")
                                    .foregroundStyle(Color.accentInk)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name).fontWeight(.medium)
                                    Text(profile.baseURL).foregroundStyle(Color.muted).lineLimit(1)
                                }
                                Spacer()
                                if profile.id == library.settings.speechID {
                                    Text("Speech").foregroundStyle(Color.accentInk)
                                }
                                if profile.id == library.settings.cleanup?.id {
                                    Text("Cleanup").foregroundStyle(Color.accentInk)
                                }
                                Image(systemName: "chevron.right").foregroundStyle(Color.muted)
                            }.padding(16).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.framedGroup()
            }
            Text("Add a connection").font(.system(size: 17, weight: .semibold))
            Text("Save a server here, then select it in My setup. API keys stay in Keychain.")
                .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                option(.lmStudio, "Text cleanup with a local model")
                Divider()
                option(.llamaCpp, "Text cleanup with a local GGUF model")
                Divider()
                option(.whisperCpp, "Speech recognition with whisper-server")
                Divider()
                option(.ollama, "Connect to another Ollama server")
                Divider()
                option(.openAI, "Speech and cleanup with an OpenAI key")
                Divider()
                option(.groq, "Speech and cleanup with a Groq key")
                Divider()
                option(.compatible, "Custom endpoint and model IDs")
            }.framedGroup()
        }.sheet(item: $editing) { profile in
            ProviderEditor(profile: profile, isNew: library.settings.provider(profile.id) == nil)
        }
    }

    private func option(_ kind: ProviderKind, _ detail: String) -> some View {
        Button {
            var profile = kind.preset()
            if kind == .llamaCpp || kind == .ollama || kind == .compatible {
                profile.model = ""
                profile.speechModel = ""
            }
            editing = profile
        } label: {
            HStack(spacing: 14) {
                Text(kind.title).fontWeight(.medium).frame(width: 142, alignment: .leading)
                Text(detail).foregroundStyle(Color.muted)
                Spacer()
                Image(systemName: "plus").foregroundStyle(Color.accentInk)
            }
            .padding(.horizontal, 16).frame(minHeight: 47).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
