/// Where Find Mixers and the Mixer session search every network the Device is on (ShowKit 0.8.0, #92): Wi-Fi and USB
/// Ethernet at once, each scan held to its own network, and a Mixer picked on one network linked there. Debug and
/// TestFlight builds only, until Eric has tried it on a device with a USB hub; the App Store build searches one network,
/// unbound, as before. Opening it up is this one rule. Read live (`MixerSearch`), since StoreKit answers after launch.
public enum MultiNetworkScanAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugAndTestFlight

    /// `environment` is nil until StoreKit has answered; only a sandbox (TestFlight) answer offers it in a Release build.
    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app, from what `DemoSignalAvailability.resolveEnvironment()` has found so far.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }
}
