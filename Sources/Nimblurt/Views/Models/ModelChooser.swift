import SwiftUI

struct ModelChooser: View {
    let role: ModelRole
    var navigate: (ModelsView.Tab) -> Void
    @Environment(Library.self) private var library
    @Environment(LocalModels.self) private var local
    @Environment(OllamaService.self) private var runtime
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(role.rawValue).font(.title2.weight(.semibold))
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text(
                role == .speech
                    ? "Choose what listens to your recording."
                    : "Choose what edits the transcript after you speak."
            )
            .foregroundStyle(Color.muted)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    systemOptions
                    ForEach(local.installed.filter(role.acceptsLocalTag), id: \.self) { tag in
                        let title = LocalModelOption.suggested.first { $0.id == tag }?.title ?? tag
                        option(
                            title, "Installed in Ollama on this Mac",
                            selected: library.settings.libraryTag(for: role) == tag
                        ) {
                            library.settings.useOllama(tag, for: role)
                        }
                    }
                    ForEach(library.settings.savedChoices(for: role, installed: local.installed)) { profile in
                        option(
                            profile.name, connectionDetail(profile),
                            selected: library.settings.route(role)?.id == profile.id
                        ) {
                            library.settings.choose(role, provider: profile)
                        }
                    }
                }
            }
            HStack {
                Button("Local models…") { navigate(.local) }
                Button("Connections…") { navigate(.connections) }
            }
        }.padding(24).frame(width: 510, height: 402).appSheetBackground()
            .task { await local.refresh(waitForStart: runtime.running) }
    }

    private func connectionDetail(_ profile: Provider) -> String {
        var parts = [role.modelID(in: profile)]
        if let url = try? profile.validatedBaseURL(), let host = url.host() {
            parts.append(host + (url.port.map { ":\($0)" } ?? ""))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private var systemOptions: some View {
        if role == .speech {
            option(
                "Apple Speech", "On this Mac · Uses your selected language",
                selected: library.settings.speechID == nil
            ) {
                library.settings.speechID = nil
            }
        } else {
            option("Off", "Keep your original wording", selected: library.settings.editor == .none) {
                library.settings.editor = .none
            }
            option(
                "Apple Intelligence",
                AppleEditor.available ? "On this Mac · No setup needed" : "Unavailable on this Mac",
                selected: library.settings.editor == .apple
            ) { library.settings.editor = .apple }
            .disabled(!AppleEditor.available)
        }
    }

    private func option(_ name: String, _ detail: String, selected: Bool, action: @escaping () -> Void)
        -> some View
    {
        let highlight = theme == .glass ? Color.accentColor.opacity(0.15) : Color.selectedRow
        return Button {
            action()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentInk : Color.muted)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if !detail.isEmpty {
                        Text(detail).foregroundStyle(Color.muted).lineLimit(2)
                            .truncationMode(.middle).help(detail)
                    }
                }
                Spacer()
            }.padding(14).background(selected ? highlight : .clear, in: .rect(cornerRadius: 10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
