/// Where the "Open in SoundcheckPlayer" button is offered; raising either level is a one-line PR after Eric tries it on a
/// device, and the store level moves only once SoundcheckPlayer is READY_FOR_SALE (a product page for an unreleased ID
/// shows an error).
public enum SoundcheckPlayerLinkAvailability {
    /// Opening SoundcheckPlayer when it is installed (harmless, and the only path testers can try before it is on sale).
    public static let openLevel: AvailabilityLevel = .debugAndTestFlight
    /// Offering the App Store page when it is not installed.
    public static let storeLevel: AvailabilityLevel = .debugOnly

    public static func isOpenOn(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        openLevel.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    public static func isStoreOn(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        storeLevel.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answers for the running app, from what `DemoSignalAvailability.resolveEnvironment()` has found so far.
    public static var isOpenOnInThisBuild: Bool { openLevel.isOnInThisBuild }
    public static var isStoreOnInThisBuild: Bool { storeLevel.isOnInThisBuild }
}
