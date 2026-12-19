import Foundation

/// Store only enough information to identify a reminder across launches.
struct UpdateOffer: Codable, Equatable {
    let build: String
    let version: String
    let channel: String?

    func isEligible(after currentBuild: String, channels: Set<String>) -> Bool {
        guard let installed = Int(currentBuild), let candidate = Int(build), candidate > installed else {
            return false
        }
        return channel.map(channels.contains) ?? true
    }
}

struct UpdateStatus: Codable {
    var offer: UpdateOffer?
    private(set) var lastSuccess: Date?
    private(set) var failed = false
    private var quietBuild: String?

    static func isDueOnLaunch(lastAttempt: Date?, now: Date = Date()) -> Bool {
        guard let lastAttempt else { return true }
        return now.timeIntervalSince(lastAttempt) >= 3600
    }

    mutating func recordSuccess(at date: Date = Date()) {
        lastSuccess = date
        failed = false
    }

    mutating func recordFailure() {
        failed = true
        offer = nil
    }

    mutating func remember(_ offer: UpdateOffer, later: Bool) {
        self.offer = offer
        if later { quietBuild = offer.build }
    }

    func shouldNotify(_ candidate: UpdateOffer) -> Bool {
        offer == candidate && quietBuild != candidate.build
    }
}
