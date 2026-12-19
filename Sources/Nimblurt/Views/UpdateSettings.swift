import SwiftUI

struct UpdateSettings: View {
    @Environment(Updates.self) private var updates
    @Environment(DictationSession.self) private var session
    @Environment(LocalModels.self) private var models
    private var release: AppRelease { updates.release }

    var body: some View {
        Section("Nimblurt") {
            LabeledContent("Version", value: "\(release.title) (\(release.build))")
            Link(
                "Release notes on GitHub",
                destination: URL(string: "https://github.com/evdeepak120202/nimblurt/releases")!)
        }
        if release.supportsUpdates {
            Section("Software updates") {
                updateStatus
                Toggle(isOn: Binding(get: { updates.automatic }, set: { updates.setAutomatic($0) })) {
                    Text("Check automatically")
                    Text("Every four hours and at launch if the last check was over an hour ago.")
                }
                Toggle(isOn: Binding(get: { updates.includesBetas }, set: { updates.setIncludesBetas($0) })) {
                    Text("Include beta releases")
                    Text(
                        updates.includesBetas
                            ? "Betas include early changes. Keep a backup of important transcripts."
                            : "You’ll stay on this build until a newer stable release is available.")
                }
                Toggle(
                    isOn: Binding(
                        get: { updates.notificationsEnabled },
                        set: { updates.setNotificationsEnabled($0) })
                ) {
                    Text("Show macOS notifications")
                    Text(
                        updates.notificationDenied
                            ? "Allow Nimblurt in System Settings → Notifications."
                            : "Get one alert per update when Nimblurt is in the background.")
                }
                .disabled(!updates.automatic)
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

    private var updateStatus: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                if let version = updates.availableVersion {
                    Label("\(version) is available", systemImage: "arrow.up.circle.fill")
                        .fontWeight(.semibold).foregroundStyle(Color.accentInk)
                }
                if updates.checkFailed {
                    Label("Couldn’t check for updates", systemImage: "exclamationmark.triangle")
                }
                if let date = updates.lastCheck {
                    Text("Last successful check \(date.formatted(date: .abbreviated, time: .shortened))")
                        .foregroundStyle(.secondary)
                } else if !updates.checkFailed && updates.availableVersion == nil {
                    Text("No checks yet").foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(checkTitle, action: updates.check)
                .disabled(!updates.canCheck || session.isBusy || models.downloading != nil)
        }
    }

    private var checkTitle: String {
        if updates.availableVersion != nil { return "Review Update…" }
        return updates.checkFailed ? "Retry Check…" : "Check for Updates…"
    }
}
