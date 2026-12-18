import SwiftUI

struct ProviderEditor: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State var profile: Provider
    let isNew: Bool

    @State private var key = ""
    @State private var hasSavedKey = false
    @State private var removeKey = false
    @State private var models: [String] = []
    @State private var discovering = false
    @State private var message: String?
    @State private var error: String?
    @State private var deleting = false
    @State private var advanced = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isNew ? "Add \(profile.kind.title)" : "Edit \(profile.kind.title)")
                    .font(.system(size: 19, weight: .semibold))
                Spacer()
            }.padding(22)
            Divider()
            Form {
                Section {
                    TextField("Name", text: $profile.name)
                    TextField("Base URL", text: $profile.baseURL)
                    if !removeKey {
                        SecureField(
                            hasSavedKey ? "Replace saved key" : "API key", text: $key,
                            prompt: Text(hasSavedKey ? "Leave blank to keep" : "Stored in Keychain"))
                    }
                    if hasSavedKey { Toggle("Remove saved key", isOn: $removeKey) }
                } footer: {
                    Text(
                        profile.isLocal
                            ? "This address connects to a server on this Mac."
                            : "Use an HTTPS server you trust. This provider can receive your data when selected."
                    )
                }
                Section {
                    if profile.kind.supportsChat {
                        modelRow("Cleanup model", value: $profile.model)
                    }
                    if profile.kind.supportsSpeech && profile.kind != .whisperCpp {
                        modelRow("Speech model", value: $profile.speechModel)
                    }
                    HStack {
                        Button(profile.kind == .whisperCpp ? "Check server" : "Find models") { discover() }
                            .disabled(discovering)
                        if discovering { ProgressView().controlSize(.small) }
                        if let message { Text(message).foregroundStyle(.secondary) }
                    }
                } footer: {
                    Text(modelHelp)
                }
                Section {
                    DisclosureGroup("Advanced settings", isExpanded: $advanced) {
                        if profile.kind.supportsChat {
                            HStack {
                                Slider(value: $profile.temperature, in: 0...1, step: 0.05) {
                                    Text("Temperature")
                                }
                                Text(profile.temperature, format: .number.precision(.fractionLength(2)))
                                    .monospacedDigit().frame(width: 38)
                            }
                            if profile.kind == .ollama {
                                Picker("Context window", selection: $profile.contextWindow) {
                                    ForEach([2048, 4096, 8192, 16384, 32768, 65536], id: \.self) {
                                        Text("\($0) tokens").tag($0)
                                    }
                                }
                            }
                        }
                        Stepper(
                            "Timeout · \(Int(profile.timeout)) seconds", value: $profile.timeout,
                            in: 10...300,
                            step: 10)
                    }
                }
            }
            .formStyle(.grouped)
            if let error {
                Notice(message: error) { self.error = nil }.padding(.horizontal).padding(.bottom)
            }
            Divider()
            HStack {
                if !isNew {
                    Button("Delete provider", role: .destructive) { deleting = true }
                        .confirmationDialog("Delete \(profile.name) and its key?", isPresented: $deleting) {
                            Button("Delete provider", role: .destructive, action: delete)
                        } message: {
                            Text("Active speech will switch to Apple Speech. Active cleanup will turn off.")
                        }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }.padding(18)
        }
        .frame(width: 530, height: 590)
        .background(Color.paper)
        .onAppear { hasSavedKey = ProviderClient.hasKey(profile.id) }
        .onChange(of: profile.baseURL) {
            models = []
            message = nil
        }
    }

    private var modelHelp: String {
        switch profile.kind {
        case .ollama:
            "Start Ollama, then find models. Use a text model for cleanup and an audio model such as gemma4:e2b for speech."
        case .whisperCpp:
            "whisper-server chooses the speech model when it starts. Use a separate port from llama.cpp."
        case .lmStudio, .llamaCpp:
            "Start the local server, then find models or enter its model ID."
        default:
            "Enter the provider’s model ID or choose a model from the server. Check that it supports the selected task."
        }
    }

    private func modelRow(_ name: String, value: Binding<String>) -> some View {
        HStack {
            TextField(name, text: value)
            if !models.isEmpty {
                Menu("Choose") {
                    ForEach(models, id: \.self) { model in
                        Button(model) { value.wrappedValue = model }
                    }
                }.fixedSize()
            }
        }
    }

    private func discover() {
        discovering = true
        message = nil
        error = nil
        let request = profile
        Task {
            defer { discovering = false }
            do {
                let results = try await ProviderClient.models(
                    request, apiKey: removeKey ? "" : (key.isEmpty ? nil : key))
                guard request.baseURL == profile.baseURL else { return }
                models = results
                message =
                    profile.kind == .whisperCpp
                    ? "Server ready"
                    : results.isEmpty
                        ? "Connected. No models found." : "Found \(results.count). Use Choose to select."
                if results.count == 1 && profile.kind.supportsChat && profile.model.isEmpty {
                    profile.model = results[0]
                }
            } catch { self.error = error.localizedDescription }
        }
    }

    private func save() {
        do {
            profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
            profile.baseURL = profile.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            profile.model = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
            profile.speechModel = profile.speechModel.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !profile.name.isEmpty else { throw ProviderError("Give this provider a name.") }
            _ = try profile.validatedBaseURL()
            guard profile.kind == .whisperCpp || !profile.model.isEmpty || !profile.speechModel.isEmpty else {
                throw ProviderError("Find models or type the name of a model first.")
            }
            if hasSavedKey, !removeKey, key.isEmpty, let old = library.settings.provider(profile.id),
                old.baseURL != profile.baseURL
            {
                throw ProviderError("Re-enter or remove the saved key when changing the server address.")
            }
            if removeKey || !key.isEmpty {
                try ProviderClient.saveKey(removeKey ? "" : key, for: profile)
            }
            if library.settings.provider(profile.id) != profile || removeKey || !key.isEmpty {
                library.settings.saveConnection(profile)
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private func delete() {
        do {
            try ProviderClient.saveKey("", for: profile.id)
            library.settings.removeProvider(id: profile.id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
