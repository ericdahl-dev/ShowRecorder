import Foundation

/// Where listening to a finished Take is offered (#1257): Debug and TestFlight builds, not the App Store build, until
/// Eric has tried it on a device (CLAUDE.md). Opening it to everyone is this one rule.
public enum TakePlaybackAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugAndTestFlight

    /// `environment` is nil until StoreKit has answered.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }
}

/// Whether a Take can be played back right now (#1257, Eric 2026-11-24): a Pro feature, and never while a Take is
/// running, starting or finishing, or while its files are being Repaired or moved. Record always wins.
public enum PlaybackAccess: Equatable, Sendable {
    case usable
    /// Free: the play bar is shown, but playing needs Pro.
    case proOnly
    /// A Take is running, starting or finishing, or its files are busy.
    case takeRunning

    /// Built by `License.playbackAccess(takeBusy:)`.
    init(limits: Bool, takeBusy: Bool) {
        if takeBusy {
            self = .takeRunning
        } else if limits {
            self = .proOnly
        } else {
            self = .usable
        }
    }

    /// What the play bar says when playing isn't possible.
    public var note: String? {
        switch self {
        case .usable: nil
        case .proOnly: "Listening to a Take is part of Pro."
        case .takeRunning: "A Take can't be played during a Take."
        }
    }
}

extension License {
    /// Whether a Take can be played back now. `takeBusy`: a Take is running, starting or finishing, or Repair, a move
    /// or recovery is working on files; the caller asks the recorder.
    public func playbackAccess(takeBusy: Bool) -> PlaybackAccess {
        PlaybackAccess(limits: limits, takeBusy: takeBusy)
    }
}
