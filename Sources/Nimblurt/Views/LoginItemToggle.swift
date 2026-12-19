import ServiceManagement
import SwiftUI

struct LoginItemToggle: View {
    @Environment(LoginItem.self) private var login

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Toggle(isOn: Binding(get: { login.enabled }, set: { login.setEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open at login")
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .disabled(!login.canToggle)

            if login.needsApproval || login.issue != nil {
                HStack(spacing: 14) {
                    Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    if login.needsApproval {
                        Button("Remove from Login Items") { login.setEnabled(false) }
                    }
                }
                .buttonStyle(.link)
            }
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            login.refresh()
        }
    }

    private var detail: String {
        if let issue = login.issue { return issue }
        if login.needsApproval { return "Allow Nimblurt in Login Items to start automatically." }
        if login.status == nil { return "Open the Nimblurt app to change this setting." }
        if !login.canToggle { return "Reopen Nimblurt from Applications to use Login Items." }
        return "Start in the menu bar with your shortcut ready."
    }
}
