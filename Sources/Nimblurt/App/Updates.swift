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

@MainActor @Observable
final class Updates: NSObject, SPUUpdaterDelegate {
    private static let betaKey = "includeBetaUpdates"
    private let defaults: UserDefaults
    private let release: AppRelease
    private var controller: SPUStandardUpdaterController?
    private var subscriptions = Set<AnyCancellable>()
    private var isBusy: () -> Bool = { false }
    private(set) var canCheck = false
    private(set) var lastCheck: Date?
    private(set) var automatic = false
    private(set) var includesBetas: Bool

    init(release: AppRelease = .current, defaults: UserDefaults = .standard) {
        self.release = release
        self.defaults = defaults
        includesBetas = defaults.object(forKey: Self.betaKey) as? Bool ?? (release.beta != nil)
    }

    var allowedChannels: Set<String> { includesBetas ? ["beta"] : [] }

    /// Only the workspace starts the updater. Setup and unbundled tests stay offline.
    func start(isBusy: @escaping () -> Bool) {
        guard release.supportsUpdates, controller == nil else { return }
        self.isBusy = isBusy
        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        controller.startUpdater()
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in self?.canCheck = $0 }
            .store(in: &subscriptions)
        updater.publisher(for: \.lastUpdateCheckDate).sink { [weak self] in self?.lastCheck = $0 }
            .store(in: &subscriptions)
        automatic = updater.automaticallyChecksForUpdates
    }

    func check() {
        guard canCheck, !isBusy() else { return }
        controller?.checkForUpdates(nil)
    }

    func setAutomatic(_ enabled: Bool) {
        guard let updater = controller?.updater else { return }
        updater.automaticallyChecksForUpdates = enabled
        automatic = updater.automaticallyChecksForUpdates
    }

    func setIncludesBetas(_ enabled: Bool) {
        includesBetas = enabled
        defaults.set(enabled, forKey: Self.betaKey)
        controller?.updater.resetUpdateCycleAfterShortDelay()
    }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> { allowedChannels }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if isBusy() {
            throw NSError(
                domain: "app.nimblurt.mac.updates", code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Finish dictation or the model download before updating."
                ])
        }
    }

    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock install: @escaping () -> Void
    ) -> Bool {
        guard isBusy() else { return false }
        whenIdle { install() }
        return true
    }

    /// A recording can begin while the update dialog is open. Wait for the last
    /// active operation to finish even if the workspace window has been closed.
    private func whenIdle(_ install: @escaping @MainActor () -> Void) {
        let busy = withObservationTracking(isBusy) {
            Task { @MainActor in self.whenIdle(install) }
        }
        if !busy { install() }
    }
}
