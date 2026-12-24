/// Where the routing check (#1400) is offered: it replaces the Soundcheck's USB Channels step, and its "Set it up for
/// recording" writes the USB routing to a live Mixer. Debug builds only, until Eric has tried it on his XR18 and an X32
/// and Undo can show the linked Mixer's real address (ericdahl-dev/ShowKit#130); then moving it up a level is its own
/// one-line PR.
public enum RoutingCheckAvailability {
    /// Where it is offered; moving it up a level is this one line.
    public static let level: AvailabilityLevel = .debugOnly

    public static func isAvailable(isDebugBuild: Bool, environment: DistributionEnvironment?) -> Bool {
        level.isOn(isDebugBuild: isDebugBuild, environment: environment)
    }

    /// The answer for the running app.
    public static var isAvailableInThisBuild: Bool { level.isOnInThisBuild }
}
