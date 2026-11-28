@testable import Recording
import Testing

/// Settings › Send test error (#1026) is for Eric's device check only: Debug and TestFlight, never the App Store.
@Suite("Test error availability")
struct TestErrorAvailabilityTests {
    @Test("Offered in Debug and TestFlight builds")
    func debugAndTestFlight() {
        #expect(TestErrorAvailability.isAvailable(isDebugBuild: true, environment: nil))
        #expect(TestErrorAvailability.isAvailable(isDebugBuild: false, environment: .sandbox))
    }

    @Test("Hidden in the App Store build, and in a Release build before StoreKit has answered")
    func notAppStore() {
        #expect(!TestErrorAvailability.isAvailable(isDebugBuild: false, environment: .production))
        #expect(!TestErrorAvailability.isAvailable(isDebugBuild: false, environment: .unknown))
        #expect(!TestErrorAvailability.isAvailable(isDebugBuild: false, environment: nil))
    }
}
