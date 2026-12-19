/// Where an out-of-space failure's crash report carries the free-space tags (#992): Debug and TestFlight builds only. The
/// App Store build never sends disk-space information on its own (Eric, 2026-12-18): the privacy manifest's DiskSpace
/// reasons allow it off the device only in a support email the user reads and sends (`SupportDiagnostics`, 7D9E.1).
public enum FreeSpaceTagsAvailability {
    /// Where it is on; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugAndTestFlight

    /// `environment` is nil until StoreKit has answered; only a sandbox (TestFlight) answer turns it on in a Release build.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app, from what `DemoSignalAvailability.resolveEnvironment()` has found so far.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }

    /// The tags `detail` adds to its crash report in this kind of build. Where the rule is off there are none at all, not
    /// even the Destination kind.
    public static func tags(for detail: OutOfSpaceDetail?, isDebugBuild: Bool, environment: DistributionEnvironment?) -> [String: String] {
        guard let detail, isAvailable(isDebugBuild: isDebugBuild, environment: environment) else { return [:] }
        return detail.tags
    }

    /// `tags(for:isDebugBuild:environment:)` for the running app.
    public static func tagsInThisBuild(for detail: OutOfSpaceDetail?) -> [String: String] {
        #if DEBUG
        let isDebugBuild = true
        #else
        let isDebugBuild = false
        #endif
        return tags(for: detail, isDebugBuild: isDebugBuild, environment: DemoSignalAvailability.environment)
    }
}
