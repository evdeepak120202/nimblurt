import Combine
import Observation
import Sparkle

/// A source build must never be silently replaced by a project release.
struct AppRelease {
    let version: String
    let build: String
    let beta: Int?
    let supportsUpdates: Bool

    static let current = AppRelease(info: Bundle.main.infoDictionary ?? [:])

    init(info: [String: Any]) {
        version = info["CFBundleShortVersionString"] as? String ?? "Development"
        build = info["CFBundleVersion"] as? String ?? "local"
        beta = info["NimblurtBeta"] as? Int
        supportsUpdates = info["NimblurtRelease"] as? Bool == true
    }

    var title: String {
        if let beta { return "\(version) Beta \(beta)" }
        return version
    }
}

/// Sparkle keeps a scheduled session open until its alert receives a reply. A menu
/// bar app can run for weeks, so finish routine checks and revalidate on Review.
/// Sparkle still owns every download, install prompt, critical update and skip.
@MainActor
private final class ReminderDriver: SPUStandardUserDriver {
    weak var updates: Updates?

    override func showUpdateFound(
        with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        if !state.userInitiated, state.stage == .notDownloaded, !item.isCriticalUpdate {
            reply(.dismiss)
            return
        }
        guard let updates else {
            reply(.dismiss)
            return
        }
        updates.whenIdle {
            guard let updates = self.updates,
                state.userInitiated || updates.automatic,
                item.channel.map(updates.allowedChannels.contains) ?? true
            else {
                reply(.dismiss)
                return
            }
            super.showUpdateFound(with: item, state: state, reply: reply)
        }
    }
}

@MainActor @Observable
final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private static let betaKey = "includeBetaUpdates"
    private static let statusKey = "updateStatus"
    private let defaults: UserDefaults
    let release: AppRelease
    private let notifications: UpdateNotifications
    private var updater: SPUUpdater?
    private var subscription: AnyCancellable?
    private var isBusy: () -> Bool = { false }
    private var inSetup = false
    private var verifiedOffer = false
    private var pendingNotificationReview = false
    private var status: UpdateStatus {
        didSet { defaults.set(try? JSONEncoder().encode(status), forKey: Self.statusKey) }
    }
    private(set) var canCheck = false
    private(set) var automatic = false
    private(set) var includesBetas: Bool

    init(release: AppRelease = .current, defaults: UserDefaults = .standard) {
        self.release = release
        self.defaults = defaults
        includesBetas = defaults.object(forKey: Self.betaKey) as? Bool ?? (release.beta != nil)
        status =
            defaults.data(forKey: Self.statusKey).flatMap {
                try? JSONDecoder().decode(UpdateStatus.self, from: $0)
            } ?? UpdateStatus()
        notifications = UpdateNotifications(defaults: defaults, installedBuild: release.build)
        super.init()
        if release.supportsUpdates, defaults === UserDefaults.standard,
            Bundle.main.bundleURL.pathExtension == "app"
        {
            notifications.prepareForLaunch()
        }
    }

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    var allowedChannels: Set<String> { includesBetas ? ["beta"] : [] }
    private var busy: Bool { inSetup || isBusy() }
    var availableVersion: String? { verifiedOffer && !busy ? status.offer?.version : nil }
    var lastCheck: Date? { status.lastSuccess }
    var checkFailed: Bool { status.failed }
    var notificationsEnabled: Bool { notifications.enabled }
    var notificationDenied: Bool { notifications.denied }

    /// Only the workspace starts the updater. Setup and unbundled tests stay offline.
    func start(isBusy: @escaping () -> Bool) {
        guard release.supportsUpdates, updater == nil, !inSetup else { return }
        self.isBusy = isBusy
        let driver = ReminderDriver(hostBundle: .main, delegate: self)
        driver.updates = self
        let updater = SPUUpdater(
            hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: self)
        do {
            try updater.start()
        } catch {
            status.recordFailure()
            notifications.clear()
            return
        }
        self.updater = updater
        subscription = updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in
            self?.canCheck = $0
        }
        automatic = updater.automaticallyChecksForUpdates
        let restore = status.offer?.isEligible(after: release.build, channels: allowedChannels) == true
        if !restore || !automatic { clearOffer() }
        notifications.start { [weak self] in self?.reviewNotification() }

        // Sparkle starts its own schedule on the next run loop. A restored offer
        // is only a hint to recheck, never a source of installation metadata.
        if automatic, !updater.sessionInProgress,
            restore || UpdateStatus.isDueOnLaunch(lastAttempt: updater.lastUpdateCheckDate)
        {
            updater.checkForUpdatesInBackground()
        }
    }

    func setInSetup(_ active: Bool) {
        inSetup = active
    }

    func check() {
        guard canCheck, !busy else { return }
        notifications.clear()
        updater?.checkForUpdates()
    }

    func setAutomatic(_ enabled: Bool) {
        guard let updater else { return }
        updater.automaticallyChecksForUpdates = enabled
        automatic = updater.automaticallyChecksForUpdates
        if !automatic { clearOffer() }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        guard updater != nil, automatic || !enabled else { return }
        notifications.setEnabled(enabled)
    }

    func setIncludesBetas(_ enabled: Bool) {
        guard enabled != includesBetas else { return }
        includesBetas = enabled
        defaults.set(enabled, forKey: Self.betaKey)
        if let offer = status.offer, !offer.isEligible(after: release.build, channels: allowedChannels) {
            clearOffer()
        }
        if automatic { updater?.resetUpdateCycleAfterShortDelay() }
    }

    private func clearOffer() {
        verifiedOffer = false
        pendingNotificationReview = false
        status.offer = nil
        notifications.clear()
    }

    private func reviewNotification() {
        guard status.offer != nil, automatic else { return }
        // A tap can arrive while Sparkle is revalidating a restored offer.
        if updater?.sessionInProgress == true {
            pendingNotificationReview = true
            return
        }
        whenIdle { [weak self] in
            guard let self, self.status.offer != nil, self.automatic else { return }
            self.check()
        }
    }

    private func notifyWhenIdle(_ offer: UpdateOffer) {
        whenIdle { [weak self] in
            guard let self, self.automatic, self.status.shouldNotify(offer) else { return }
            self.notifications.present(build: offer.build, version: offer.version) { [weak self] in
                guard let self else { return false }
                return !self.busy && self.automatic && self.status.shouldNotify(offer)
            }
        }
    }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> { allowedChannels }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        // A scheduled feed fetch cannot interrupt dictation. Its reminder waits
        // for idle, even if capture began after the request was sent.
        if updateCheck == .updates && busy {
            throw NSError(
                domain: "app.nimblurt.mac.updates", code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Finish dictation or the model download before updating."
                ])
        }
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        status.recordSuccess()
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        status.recordSuccess()
        clearOffer()
    }

    func updater(
        _ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        let offer = UpdateOffer(
            build: item.versionString, version: item.displayVersionString, channel: item.channel)
        guard choice == .dismiss, state.stage == .notDownloaded, item.signingValidationStatus == .succeeded,
            automatic || state.userInitiated,
            offer.isEligible(after: release.build, channels: allowedChannels)
        else {
            clearOffer()
            return
        }
        remember(offer, later: state.userInitiated || item.isCriticalUpdate)
    }

    func remember(_ offer: UpdateOffer, later: Bool) {
        if status.offer != offer { notifications.clear() }
        status.remember(offer, later: later)
        verifiedOffer = true
        if later {
            notifications.clear()
        } else {
            notifyWhenIdle(offer)
        }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        if pendingNotificationReview {
            pendingNotificationReview = false
            if error == nil { reviewNotification() }
        }
        guard let error = error as NSError? else { return }
        if error.domain == SUSparkleErrorDomain,
            [SUError.noUpdateError, .installationCanceledError, .installationAuthorizeLaterError]
                .contains(where: { Int($0.rawValue) == error.code })
        {
            return
        }
        verifiedOffer = false
        status.recordFailure()
        notifications.clear()
    }

    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock install: @escaping () -> Void
    ) -> Bool {
        guard busy else { return false }
        whenIdle { install() }
        return true
    }

    /// A recording can begin while the update dialog is open. Wait for the last
    /// active operation to finish even if the workspace window has been closed.
    func whenIdle(_ action: @escaping @MainActor () -> Void) {
        guard busy else {
            action()
            return
        }
        _ = withObservationTracking {
            busy
        } onChange: { [weak self] in
            Task { @MainActor in self?.whenIdle(action) }
        }
    }
}
