import Recording
import Testing

/// The routing check (#1400) writes to a live Mixer, so it starts in Debug builds only, until Eric has tried it on his
/// XR18 and an X32 (CLAUDE.md, availability levels).
@Suite("Routing check availability")
struct RoutingCheckAvailabilityTests {
    @Test("Debug builds offer it whatever the environment; no Release build does, not even TestFlight")
    func debugOnly() {
        for environment: DistributionEnvironment? in [nil, .unknown, .sandbox, .production] {
            #expect(RoutingCheckAvailability.isAvailable(isDebugBuild: true, environment: environment))
            #expect(!RoutingCheckAvailability.isAvailable(isDebugBuild: false, environment: environment))
        }
    }
}

@Suite("Routing check in this build")
struct RoutingCheckAvailabilityThisBuildTests {
    @Test("A Debug build offers it; a Release build never does")
    func thisBuild() {
        #if DEBUG
        #expect(RoutingCheckAvailability.isAvailableInThisBuild)
        #else
        #expect(!RoutingCheckAvailability.isAvailableInThisBuild)
        #endif
    }
}
