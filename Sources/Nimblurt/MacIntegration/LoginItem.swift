import AppKit
import Observation
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

/// macOS owns this preference. A user can revoke it without opening Nimblurt.
@MainActor @Observable
final class LoginItem {
    private let service: (any LoginItemService)?
    private(set) var status: SMAppService.Status?
    private(set) var issue: String?

    convenience init() {
        let bundled = Bundle.main.bundleURL.pathExtension == "app"
        self.init(service: bundled ? SMAppService.mainApp : nil)
    }

    init(service: (any LoginItemService)?) {
        self.service = service
        status = service?.status
    }

    /// Read synchronously in applicationDidFinishLaunching while the launch event is current.
    static var launchedAtLogin: Bool {
        isLoginEvent(NSAppleEventManager.shared().currentAppleEvent)
    }

    static func isLoginEvent(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass, event.eventID == kAEOpenApplication else {
            return false
        }
        let reason = event.paramDescriptor(forKeyword: keyAEPropData)
        return reason?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    var enabled: Bool { status == .enabled }
    var needsApproval: Bool { status == .requiresApproval }
    var canToggle: Bool { status == .notRegistered || enabled }
    private var registered: Bool { enabled || needsApproval }

    func refresh() {
        let current = service?.status
        if status != current { issue = nil }
        status = current
    }

    func setEnabled(_ requested: Bool) {
        guard let service else { return }
        refresh()
        // A pending item is already registered. Only the user can grant approval.
        guard registered != requested, canToggle || needsApproval else { return }
        let failure: String
        do {
            if requested {
                try service.register()
            } else {
                try service.unregister()
            }
            failure = "macOS hasn’t confirmed the change. Check Login Items."
        } catch {
            failure =
                requested
                ? "Couldn’t add Nimblurt to Login Items."
                : "Couldn’t remove Nimblurt from Login Items."
        }
        // A concurrent change in System Settings can also cause an error.
        refresh()
        issue = registered == requested ? nil : failure
    }
}
