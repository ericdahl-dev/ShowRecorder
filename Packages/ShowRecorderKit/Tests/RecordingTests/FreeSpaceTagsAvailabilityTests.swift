@testable import Recording
import Testing

/// An out-of-space crash report carries free-space tags only from Debug and TestFlight builds (#992, Eric 2026-12-18): the
/// App Store build never sends disk-space information on its own.
@Suite("Free-space tags availability")
struct FreeSpaceTagsAvailabilityTests {
    let detail = OutOfSpaceDetail(destination: .drive, free: .init(importantBytes: 1_234, availableBytes: 5_678))

    @Test("Debug and TestFlight builds send the Destination kind and both figures on a 640")
    func debugAndTestFlightSendThem() {
        let builds: [(Bool, DistributionEnvironment?)] = [(true, nil), (true, .production), (false, .sandbox)]
        for (isDebugBuild, environment) in builds {
            #expect(FreeSpaceTagsAvailability.tags(for: detail, isDebugBuild: isDebugBuild, environment: environment) == detail.tags)
        }
    }

    @Test("The App Store build sends no disk-space tags on a 640, not even the Destination kind")
    func appStoreSendsNone() {
        #expect(FreeSpaceTagsAvailability.tags(for: detail, isDebugBuild: false, environment: .production).isEmpty)
    }

    @Test("A Release build StoreKit hasn't placed yet sends none either")
    func unknownReleaseSendsNone() {
        #expect(FreeSpaceTagsAvailability.tags(for: detail, isDebugBuild: false, environment: nil).isEmpty)
        #expect(FreeSpaceTagsAvailability.tags(for: detail, isDebugBuild: false, environment: .unknown).isEmpty)
    }

    @Test("Any other failure has no tags in any build")
    func noDetailNoTags() {
        #expect(FreeSpaceTagsAvailability.tags(for: nil, isDebugBuild: true, environment: .sandbox).isEmpty)
    }
}
