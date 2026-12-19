import SwiftUI

struct ControlStrip: View {
    @Environment(Library.self) private var library
    @Environment(\.appTheme) private var theme
    var configureModels: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                MicrophonePicker()
            } label: {
                field("Microphone", microphoneName, "mic")
            }
            Divider().frame(height: 32)
            Menu {
                EditorPicker()
                Divider()
                Button("Manage models…", action: configureModels)
            } label: {
                field("Cleanup", library.settings.currentModel(.cleanup), "wand.and.stars")
            }
            Divider().frame(height: 32)
            Menu {
                StylePicker()
            } label: {
                field(
                    "Writing style",
                    library.settings.editor == .none ? "Original" : library.settings.style.rawValue,
                    "textformat")
            }.disabled(library.settings.editor == .none)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(
            horizontal: false, vertical: true
        )
        .frame(height: theme == .glass ? 60 : 74)
        .overlay(alignment: .top) { if theme == .classic { Divider() } }
    }

    private var microphoneName: String {
        let id = library.settings.deviceID
        if id.isEmpty { return "System default" }
        return SpeechCapture.microphones().first { $0.id == id }?.name ?? "Disconnected"
    }

    private func field(_ label: String, _ value: String, _ icon: String) -> some View {
        let secondary = theme == .glass ? Color.secondary : Color.muted
        return HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.system(size: 12)).foregroundStyle(secondary)
                Text(value).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme == .glass ? Color.primary : Color.headline)
                    .lineLimit(1).minimumScaleFactor(0.91)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(secondary)
        }
        .padding(.horizontal, 13).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .help("\(label) · \(value)")
    }
}

struct MicrophonePicker: View {
    @Environment(Library.self) private var library
    var body: some View {
        @Bindable var library = library
        Picker("Microphone", selection: $library.settings.deviceID) {
            Text("System default").tag("")
            ForEach(SpeechCapture.microphones(), id: \.id) { mic in
                Text(mic.name).tag(mic.id)
            }
        }
    }
}

struct StylePicker: View {
    @Environment(Library.self) private var library
    var body: some View {
        @Bindable var library = library
        Picker("Writing style", selection: $library.settings.style) {
            ForEach(WritingStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }
}

struct EditorPicker: View {
    @Environment(Library.self) private var library
    var body: some View {
        @Bindable var library = library
        Picker("Text cleanup", selection: $library.settings.editor) {
            Text("Off").tag(EditorChoice.none)
            Text(AppleEditor.available ? "Apple Intelligence" : "Apple Intelligence (unavailable)")
                .tag(EditorChoice.apple).disabled(!AppleEditor.available)
            ForEach(library.settings.providers.filter { $0.kind.supportsChat && !$0.model.isEmpty }) {
                provider in
                Text("\(provider.name) · \(provider.model)").tag(EditorChoice.server(provider.id))
            }
        }
    }
}
