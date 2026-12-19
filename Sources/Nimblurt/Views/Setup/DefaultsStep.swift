import SwiftUI

struct DefaultsStep: View {
    let advance: () -> Void
    @Environment(Library.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SetupHeading(
                title: "Make it yours",
                detail: library.settings.speech == nil && library.settings.cleanup == nil
                    ? "Apple Speech runs on this Mac. Add Ollama or another provider later in Models."
                    : "Your existing providers stay selected. Practice always uses on-device speech.")
            // A Login Items approval request can add a second action row.
            // Keep navigation reachable even at the minimum window height.
            ViewThatFits(in: .vertical) {
                preferences.fixedSize(horizontal: false, vertical: true)
                ScrollView { preferences }.scrollBounceBehavior(.basedOnSize)
            }
            Button("Try dictation", action: advance)
                .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
        }
    }

    private var preferences: some View {
        @Bindable var library = library
        return VStack(spacing: 0) {
            row("Language") { LanguageMenu() }
            Divider()
            row("Text cleanup") {
                EditorPicker().labelsHidden().frame(maxWidth: 200, alignment: .trailing)
            }
            Divider()
            row("Shortcut") {
                Picker("Shortcut", selection: $library.settings.talkKey) {
                    ForEach(TalkKey.allCases, id: \.self) { key in Text(key.title).tag(key) }
                }.labelsHidden().fixedSize()
            }
            Picker("Recording mode", selection: $library.settings.toggle) {
                Text("Hold to talk").tag(false)
                Text("Press to start and stop").tag(true)
            }.pickerStyle(.segmented).labelsHidden().padding(.bottom, 10)
            Divider()
            row("Save transcripts on this Mac") {
                Toggle("Save transcripts", isOn: $library.settings.keepHistory)
                    .toggleStyle(.switch).labelsHidden()
            }
            Divider()
            LoginItemToggle()
                .font(.system(size: 14, weight: .medium))
                .padding(.top, 9)
        }
    }

    private func row(_ label: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: 14, weight: .medium))
            Spacer(minLength: 0)
            control()
        }
        .frame(minHeight: 40)
    }
}
