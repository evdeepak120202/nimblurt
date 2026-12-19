import AppKit
import Observation
import UserNotifications

/// Keep the system notification center out of source builds and unbundled tests.
@MainActor
struct UpdateNotificationClient {
    var isActive: @MainActor () -> Bool = { NSApp.isActive }
    var register: @MainActor (UNUserNotificationCenterDelegate) -> Void = {
        UNUserNotificationCenter.current().delegate = $0
    }
    var authorized: @MainActor (_ request: Bool) async -> Bool = { request in
        let center = UNUserNotificationCenter.current()
        if request {
            return (try? await center.requestAuthorization(options: [.alert])) == true
        }
        return await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                let status = settings.authorizationStatus
                continuation.resume(returning: status == .authorized || status == .provisional)
            }
        }
    }
    var post: @MainActor (_ identifier: String, _ version: String) async throws -> Void = {
        identifier, version in
        let content = UNMutableNotificationContent()
        content.title = "Nimblurt \(version) is available"
        content.body = "Review the changes and choose when to install."
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }
    var remove: @MainActor (String) -> Void = { identifier in
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

@MainActor @Observable
final class UpdateNotifications: NSObject, UNUserNotificationCenterDelegate {
    private enum Key {
        static let enabled = "updateNotificationsEnabled"
        static let posted = "notifiedUpdateBuilds"
        static let outstanding = "outstandingUpdateBuild"
    }

    private let defaults: UserDefaults
    private let installedBuild: Int
    private let client: UpdateNotificationClient
    private var onReview: (@MainActor () -> Void)?
    private var launchResponse: String?
    private var authorization: Task<Void, Never>?
    private var delivery: Task<Void, Never>?
    private(set) var enabled: Bool
    private(set) var denied = false

    init(
        defaults: UserDefaults, installedBuild: String = AppRelease.current.build,
        client: UpdateNotificationClient = UpdateNotificationClient()
    ) {
        self.defaults = defaults
        self.installedBuild = Int(installedBuild) ?? .max
        self.client = client
        enabled = defaults.bool(forKey: Key.enabled)
    }

    /// A click can launch the app before the workspace has started Sparkle.
    func prepareForLaunch() {
        if enabled { client.register(self) }
        if let build = outstanding, !enabled || !isNewer(build) { clear() }
    }

    func start(onReview: @escaping @MainActor () -> Void) {
        guard self.onReview == nil else { return }
        self.onReview = onReview
        NotificationCenter.default.addObserver(
            self, selector: #selector(becameActive(_:)),
            name: NSApplication.didBecomeActiveNotification, object: nil)
        refreshAuthorization()
        if let launchResponse { review(identifier: launchResponse) }
    }

    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }
        self.enabled = enabled
        defaults.set(enabled, forKey: Key.enabled)
        authorization?.cancel()
        authorization = nil
        denied = false
        if enabled {
            client.register(self)
            checkAuthorization(request: true)
        } else {
            clear()
        }
    }

    @objc private func becameActive(_ notification: Notification) {
        refreshAuthorization()
    }

    private func refreshAuthorization() {
        if enabled, authorization == nil { checkAuthorization(request: false) }
    }

    private func checkAuthorization(request: Bool) {
        authorization = Task {
            guard !Task.isCancelled else { return }
            let allowed = await client.authorized(request)
            guard !Task.isCancelled else { return }
            denied = !allowed
            authorization = nil
            if denied { clear() }
        }
    }

    private var outstanding: String? { defaults.string(forKey: Key.outstanding) }
    private var posted: [String] { defaults.stringArray(forKey: Key.posted) ?? [] }

    private func isNewer(_ build: String) -> Bool {
        (Int(build) ?? 0) > installedBuild
    }

    private func identifier(for build: String) -> String { "app.nimblurt.mac.update.\(build)" }

    /// Sparkle supplies the eligible version. Notification clicks never authorize an install.
    func present(
        build: String, version: String, whileEligible: @escaping @MainActor () -> Bool = { true }
    ) {
        guard enabled, onReview != nil, isNewer(build), !posted.contains(build), !client.isActive(),
            whileEligible()
        else { return }
        clear()
        refreshAuthorization()
        delivery = Task {
            await authorization?.value
            guard !Task.isCancelled, !denied, !client.isActive(), whileEligible() else { return }
            let identifier = self.identifier(for: build)
            // Reserve this build before yielding, so repeated callbacks cannot alert twice.
            defaults.set(posted.filter { isNewer($0) } + [build], forKey: Key.posted)
            defaults.set(build, forKey: Key.outstanding)
            do {
                try await client.post(identifier, version)
                if Task.isCancelled { client.remove(identifier) }
            } catch {
                defaults.set(posted.filter { $0 != build }, forKey: Key.posted)
                if outstanding == build { clear() }
            }
        }
    }

    func clear() {
        delivery?.cancel()
        delivery = nil
        launchResponse = nil
        guard let build = outstanding else { return }
        defaults.removeObject(forKey: Key.outstanding)
        client.remove(identifier(for: build))
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await review(identifier: response.notification.request.identifier)
    }

    func review(identifier: String) {
        guard enabled, let build = outstanding, isNewer(build), identifier == self.identifier(for: build)
        else { return }
        guard let onReview else {
            launchResponse = identifier
            return
        }
        clear()
        onReview()
    }
}
