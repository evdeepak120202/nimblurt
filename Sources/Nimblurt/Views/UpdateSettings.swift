import SwiftUI

struct UpdateSettings: View {
    @Environment(Updates.self) private var updates
    @Environment(DictationSession.self) private var session
    @Environment(LocalModels.self) private var models
    private let release = AppRelease.current

    var body: some View {
        Section("Nimblurt") {
            LabeledContent("Version", value: "\(release.title) (\(release.build))")
            Link(
                "Release notes on GitHub",
                destination: URL(string: "https://github.com/evdeepak120202/nimblurt/releases")!)
        }
        if release.supportsUpdates {
            Section("Software updates") {
                Toggle(
                    "Check for updates daily",
                    isOn: Binding(get: { updates.automatic }, set: { updates.setAutomatic($0) }))
                Toggle(
                    "Include beta releases",
                    isOn: Binding(get: { updates.includesBetas }, set: { updates.setIncludesBetas($0) }))
                Text(
                    updates.includesBetas
                        ? "Betas include early changes. Keep a backup of important transcripts."
                        : "You’ll stay on this build until a newer stable release is available."
                )
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let date = updates.lastCheck {
                        Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))")
                    } else {
                        Text("No checks yet")
                    }
                    Spacer()
                    Button("Check for Updates…", action: updates.check)
                        .disabled(!updates.canCheck || session.isBusy || models.downloading != nil)
                }
            }
            Section {
                Text(
                    "Nimblurt checks GitHub for signed releases. You choose when to install. Update checks never include audio, transcripts or provider settings."
                )
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Section {
                Text("Built from source. Pull the latest changes and rebuild to update this copy.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
