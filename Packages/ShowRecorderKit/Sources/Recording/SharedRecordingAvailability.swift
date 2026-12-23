/// Where "Let other apps play while recording" (#1486) is offered: Debug and TestFlight builds, never the App Store build,
/// until Eric has recorded a Take on a device with a second app playing over the same USB route. It is also Pro.
public enum SharedRecordingAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugAndTestFlight

    /// `environment` is nil until StoreKit has answered; only a sandbox (TestFlight) answer offers it in a Release build.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app, from what `DemoSignalAvailability.resolveEnvironment()` has found so far.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }
}

/// The audio session a get-ready opens on iOS (#1486).
public enum RecordingSessionKind: Equatable, Sendable {
    /// Record only, as every Take did before #1486: other apps' playback stops.
    case standard
    /// Record while other apps keep playing ("Let other apps play while recording").
    case shared
    /// The Debug headphone monitor experiment (#233).
    case monitor

    /// The monitor experiment wins when it is on too. Otherwise the shared session needs Pro, the availability rule and
    /// the setting; without all three it is exactly the session of before #1486.
    public static func choose(isPro: Bool, isAvailable: Bool, letOthersPlay: Bool, monitorExperiment: Bool) -> Self {
        if monitorExperiment { return .monitor }
        return isPro && isAvailable && letOthersPlay ? .shared : .standard
    }

    /// For a get-ready: during a Take (a media-services reset replaces the device mid-Take) it is `kept`, the Take's own
    /// session, so the category never changes under a running Take; between Takes, `choose`.
    public static func forGetReady(
        isRecording: Bool, kept: Self, isPro: Bool, isAvailable: Bool, letOthersPlay: Bool, monitorExperiment: Bool
    ) -> Self {
        if isRecording { return kept }
        return choose(isPro: isPro, isAvailable: isAvailable, letOthersPlay: letOthersPlay, monitorExperiment: monitorExperiment)
    }
}
