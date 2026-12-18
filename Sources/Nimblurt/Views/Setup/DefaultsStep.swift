import SwiftUI

struct DefaultsStep: View {
    let advance: () -> Void
    @Environment(Library.self) private var library

    var body: some View {
        @Bindable var library = library
        VStack(alignment: .leading, spacing: 21) {
            SetupHeading(
                title: "Make it yours",
                detail: library.settings.speech == nil && library.settings.cleanup == nil
                    ? "Apple Speech runs on this Mac. Add Ollama or another provider later in Models."
                    : "Your existing providers stay selected. Practice always uses on-device speech.")
            VStack(spacing: 0) {
                row("Language") { LanguageMenu() }
                    .frame(minHeight: 44)
                Divider()
                row("Text cleanup") {
                    EditorPicker().labelsHidden().frame(maxWidth: 200, alignment: .trailing)
                }.frame(minHeight: 44)
                Divider()
                row("Shortcut") {
                    Picker("Shortcut", selection: $library.settings.talkKey) {
                        ForEach(TalkKey.allCases, id: \.self) { key in Text(key.title).tag(key) }
                    }.labelsHidden().fixedSize()
                }.frame(minHeight: 44)
                Picker("Recording mode", selection: $library.settings.toggle) {
                    Text("Hold to talk").tag(false)
                    Text("Press to start and stop").tag(true)
                }.pickerStyle(.segmented).labelsHidden().padding(.top, 3).padding(.bottom, 12)
                Divider()
                row("Save transcripts on this Mac") {
                    Toggle("Save transcripts", isOn: $library.settings.keepHistory)
                        .toggleStyle(.switch).labelsHidden()
                }.frame(minHeight: 45)
            }
            Button("Try dictation", action: advance)
                .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
        }
    }

    private func row(_ label: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: 14, weight: .medium))
            Spacer(minLength: 0)
            control()
        }
    }
}
