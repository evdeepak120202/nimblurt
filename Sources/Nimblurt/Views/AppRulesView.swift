import SwiftUI
import UniformTypeIdentifiers

struct AppRulesView: View {
    @Environment(Library.self) private var library
    @State private var editing: AppRule?
    @State private var issue: String?

    private var rules: [AppRule] {
        (library.settings.appRules ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        let saved = rules
        VStack(alignment: .leading, spacing: 17) {
            PageHeader("App rules") {
                Button("Add app", systemImage: "plus", action: chooseApp)
                    .buttonStyle(ActionStyle(compact: true)).keyboardShortcut("n")
            }
            Text("When you start dictation with the shortcut, the active app’s rule applies.")
                .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            if let issue { Notice(message: issue) { self.issue = nil } }
            if saved.isEmpty {
                examples
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(saved) { rule in
                            if rule.id != saved.first?.id { Divider().padding(.leading, 68) }
                            row(rule, detail: summary(rule))
                        }
                    }.framedGroup()
                }
            }
        }
        .sheet(item: $editing) { rule in
            AppRuleEditor(draft: rule)
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Create your first rule").font(.system(size: 17, weight: .semibold))
            Text("Edit an example before saving, or choose another app above.")
                .foregroundStyle(Color.muted)
            VStack(spacing: 0) {
                row(
                    AppRule(bundleID: "com.apple.mail", name: "Mail", style: .formal, output: .review),
                    detail: "Review a draft before pasting it into an email."
                )
                Divider().padding(.leading, 68)
                row(
                    AppRule(
                        bundleID: "com.apple.Notes", name: "Notes", useOnDeviceOnly: true, skipHistory: true),
                    detail: "Process notes on this Mac and keep them out of history."
                )
                Divider().padding(.leading, 68)
                row(
                    AppRule(
                        bundleID: "com.apple.Terminal", name: "Terminal", output: .copy, skipCleanup: true),
                    detail: "Copy commands to the clipboard and skip cleanup."
                )
            }.framedGroup().padding(.top, 4)
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ rule: AppRule, detail: String) -> some View {
        Button {
            editing = rule
        } label: {
            HStack(spacing: 14) {
                AppIcon(bundleID: rule.bundleID)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rule.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(detail).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Color.muted).font(
                    .caption.weight(.semibold))
            }
            .padding(.horizontal, 16).padding(.vertical, 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Edit rule for \(rule.name) (\(rule.bundleID))")
    }

    private func summary(_ rule: AppRule) -> String {
        var parts = [String]()
        if rule.useOnDeviceOnly { parts.append("On-device only") }
        if rule.skipCleanup {
            parts.append("No cleanup")
        } else if let style = rule.style {
            parts.append(style.rawValue)
        }
        if let output = rule.output { parts.append(output.rawValue) }
        if rule.skipHistory { parts.append("No history") }
        if let mode = rule.pasteMode { parts.append(mode.rawValue) }
        return parts.isEmpty ? "Uses defaults" : parts.joined(separator: "  ·  ")
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.prompt = "Choose app"
        panel.message = "Choose a Mac app to customize its dictation settings."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty else {
            issue = "This app has no bundle identifier. Choose another application."
            return
        }
        issue = nil
        let name = FileManager.default.displayName(atPath: url.path)
        editing =
            rules.first { $0.bundleID == id }
            ?? AppRule(bundleID: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
    }
}

private struct AppIcon: View {
    let bundleID: String

    var body: some View {
        Group {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit()
            } else {
                Image(systemName: "app.dashed").font(.title).foregroundStyle(Color.muted)
            }
        }
        .frame(width: 38, height: 38).accessibilityHidden(true)
    }
}

private struct AppRuleEditor: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State var draft: AppRule
    @State private var removing = false

    private var existing: AppRule? { library.settings.appRules?.first { $0.id == draft.id } }

    private var effective: Preferences {
        var preview = library.settings
        preview.appRules = [draft]
        return preview.forApplication(draft.id)
    }

    private var hasOverrides: Bool {
        draft.style != nil || draft.output != nil || draft.useOnDeviceOnly || draft.skipCleanup
            || draft.skipHistory || draft.pasteMode != nil
    }

    var body: some View {
        let defaults = library.settings
        let preview = effective
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppIcon(bundleID: draft.bundleID)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rule for \(draft.name)").font(.title2.weight(.semibold)).lineLimit(1)
                    Text(draft.bundleID).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
            }.padding(20)
            Divider()
            Form {
                Section {
                    Picker("Output", selection: $draft.output) {
                        Text("Default (\(defaults.output.rawValue))").tag(nil as OutputMode?)
                        ForEach(OutputMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(Optional(mode))
                        }
                    }
                    if preview.output == .insert {
                        Picker("Insertion", selection: $draft.pasteMode) {
                            Text(PasteMode.automatic.rawValue).tag(nil as PasteMode?)
                            Text(PasteMode.field.rawValue).tag(Optional(PasteMode.field))
                            Text(PasteMode.window.rawValue).tag(Optional(PasteMode.window))
                        }
                        if draft.pasteMode == .window {
                            Text(
                                "For editors that hide the caret. Stay in the same field. When only the window can be checked, Nimblurt sends Paste once and skips Return."
                            )
                            .font(.callout).foregroundStyle(.secondary).fixedSize(
                                horizontal: false, vertical: true)
                        }
                    }
                    Picker("Writing style", selection: $draft.style) {
                        Text("Default (\(defaults.style.rawValue))").tag(nil as WritingStyle?)
                        ForEach(WritingStyle.allCases, id: \.self) { style in
                            Text(style.rawValue).tag(Optional(style))
                        }
                    }.disabled(draft.skipCleanup)
                    Toggle("Skip cleanup", isOn: $draft.skipCleanup)
                } footer: {
                    if preview.editor == .none {
                        Text("Writing styles only apply when a cleanup model is active.")
                    } else if preview.style == .custom {
                        Text("Custom uses the instructions saved in Models.")
                    }
                }
                Section {
                    Toggle("Use on-device models only", isOn: $draft.useOnDeviceOnly)
                    Toggle("Exclude new transcripts from history", isOn: $draft.skipHistory)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(processingNote(preview)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if existing != nil {
                    Button("Remove rule", role: .destructive) { removing = true }
                        .confirmationDialog(
                            "Remove this rule?", isPresented: $removing, titleVisibility: .visible
                        ) {
                            Button("Remove rule", role: .destructive) { commit(removing: true) }
                        } message: {
                            Text("\(draft.name) will use the default settings again.")
                        }
                } else if !hasOverrides {
                    Text("Choose a setting to override.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save rule") { commit(removing: false) }
                    .keyboardShortcut(.defaultAction).disabled(!hasOverrides || existing == draft)
            }.padding(18)
        }
        .frame(width: 510, height: 543)
    }

    private func processingNote(_ preview: Preferences) -> String {
        if draft.useOnDeviceOnly {
            return preview.editor == .apple
                ? "Apple Speech and Apple Intelligence process dictation on this Mac. No model servers are used."
                : "Apple Speech transcribes on this Mac without cleanup. No model servers are used."
        }
        let speech = preview.speech?.name ?? "Apple Speech"
        if preview.editor == .none { return "\(speech) transcribes audio. Cleanup is off." }
        return "\(speech) transcribes audio. \(preview.editorName) edits the transcript."
    }

    private func commit(removing: Bool) {
        var rules = (library.settings.appRules ?? []).filter { $0.id != draft.id }
        if !removing { rules.append(draft) }
        library.settings.appRules = rules.isEmpty ? nil : rules
        dismiss()
    }
}
