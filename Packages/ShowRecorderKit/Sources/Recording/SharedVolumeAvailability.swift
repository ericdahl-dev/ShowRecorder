/// Where a Drive folder on the Device's own volume is noticed (#992): Settings says so, and both Copies count against that
/// one volume's free space (the space reserve, time left and Repair). Debug only until Eric has recorded a Take with such a
/// folder on a device. Off, every Destination counts alone, as before. The environment is the one `DemoSignalAvailability`
/// resolves from StoreKit.
public enum SharedVolumeAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugOnly

    /// `environment` is nil until StoreKit has answered; only a sandbox (TestFlight) answer offers it in a Release build.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app, from what `DemoSignalAvailability.resolveEnvironment()` has found so far.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }
}
