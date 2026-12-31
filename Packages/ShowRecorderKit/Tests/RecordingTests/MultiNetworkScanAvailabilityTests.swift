@testable import Recording
import Testing

/// Find Mixers and the Mixer session search every network the Device is on (ShowKit 0.8.0, #92) in Debug and TestFlight
/// builds only, until Eric has tried it with a USB hub; the App Store build searches one network, as before. Opening it
/// up is this one rule.
@Suite("Every-network search availability")
struct MultiNetworkScanAvailabilityTests {
    @Test("It is at the Debug + TestFlight level (#92)")
    func level() {
        #expect(MultiNetworkScanAvailability.level == .debugAndTestFlight)
    }

    @Test("Debug builds offer it whatever the environment, even before it is known")
    func debugBuild() {
        for environment: DistributionEnvironment? in [nil, .unknown, .sandbox, .production] {
            #expect(MultiNetworkScanAvailability.isAvailable(isDebugBuild: true, environment: environment))
        }
    }

    @Test("TestFlight (sandbox) builds offer it")
    func testFlightBuild() {
        #expect(MultiNetworkScanAvailability.isAvailable(isDebugBuild: false, environment: .sandbox))
    }

    @Test("The App Store (production) build doesn't, nor a Release build whose environment is unknown or not yet answered")
    func appStoreBuild() {
        #expect(!MultiNetworkScanAvailability.isAvailable(isDebugBuild: false, environment: .production))
        #expect(!MultiNetworkScanAvailability.isAvailable(isDebugBuild: false, environment: .unknown))
        #expect(!MultiNetworkScanAvailability.isAvailable(isDebugBuild: false, environment: nil))
    }
}
