import Foundation
@testable import Recording
import Testing

@Suite("Demo signal availability")
struct DemoSignalAvailabilityTests {
    @Test("Debug builds offer the Demo signal whatever the environment, even before it is known")
    func debugBuild() {
        for environment: DistributionEnvironment? in [nil, .unknown, .sandbox, .production] {
            #expect(DemoSignalAvailability.isAvailable(isDebugBuild: true, environment: environment))
        }
    }

    @Test("TestFlight (sandbox) builds offer it")
    func testFlightBuild() {
        #expect(DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: .sandbox))
    }

    @Test("The App Store (production) build does not")
    func appStoreBuild() {
        #expect(!DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: .production))
    }

    @Test("A Release build whose environment is unknown or not yet answered does not")
    func unknownEnvironment() {
        #expect(!DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: nil))
        #expect(!DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: .unknown))
    }
}

/// What `resolveEnvironment()` keeps across several StoreKit answers in one launch (#994). Each test feeds its own
/// `Resolved`, so no static state is shared between tests.
@Suite("Demo signal availability: answers in one launch")
struct DemoSignalResolvedTests {
    private func kept(after answers: [DistributionEnvironment]) -> (kept: DistributionEnvironment?, returned: [DistributionEnvironment]) {
        let resolved = DemoSignalAvailability.Resolved()
        let returned = answers.map { resolved.remember($0) }
        return (resolved.environment, returned)
    }

    @Test("Nothing is kept before the first answer")
    func noAnswerYet() {
        #expect(DemoSignalAvailability.Resolved().environment == nil)
    }

    @Test("A failed answer after TestFlight keeps TestFlight, so the Demo signal stays offered")
    func sandboxThenUnknown() {
        let result = kept(after: [.sandbox, .unknown])
        #expect(result.kept == .sandbox)
        #expect(result.returned == [.sandbox, .sandbox])
        #expect(DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: result.kept))
    }

    @Test("A failed answer after the App Store keeps the App Store")
    func productionThenUnknown() {
        let result = kept(after: [.production, .unknown, .unknown])
        #expect(result.kept == .production)
        #expect(result.returned == [.production, .production, .production])
    }

    @Test("A launch that starts offline picks up TestFlight once StoreKit answers")
    func unknownThenSandbox() {
        let result = kept(after: [.unknown, .sandbox])
        #expect(result.kept == .sandbox)
        #expect(result.returned == [.unknown, .sandbox])
        #expect(DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: result.kept))
    }

    @Test("Only failed answers keep unknown")
    func onlyUnknown() {
        let result = kept(after: [.unknown, .unknown])
        #expect(result.kept == .unknown)
        #expect(!DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: result.kept))
    }

    @Test("Two verified answers that differ keep the newer one")
    func verifiedThenOtherVerified() {
        #expect(kept(after: [.sandbox, .production]).kept == .production)
        #expect(kept(after: [.production, .sandbox]).kept == .sandbox)
    }
}

/// The last verified environment, saved for a launch where StoreKit can't answer: a TestFlight build opened on a
/// mixer's Wi-Fi with no internet (#994). Each test has its own defaults suite, standing in for the device across launches.
@Suite("Demo signal availability: the last verified environment across launches")
struct DemoSignalLastVerifiedTests {
    /// The receipt file's name in a TestFlight build, and in the App Store build.
    static let testFlightReceipt = "sandboxReceipt"
    static let appStoreReceipt = "receipt"

    /// Feeds `answers` in order (nil: StoreKit couldn't answer), each with its receipt name, and returns what each settled to.
    private func settled(_ answers: [(fresh: DistributionEnvironment?, receipt: String?)]) throws -> [DistributionEnvironment] {
        let suite = "DemoSignalLastVerifiedTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        return answers.map { DemoSignalAvailability.LastVerified.settle($0.fresh, receiptName: $0.receipt, defaults: defaults) }
    }

    private func offered(_ environment: DistributionEnvironment?) -> Bool {
        DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: environment)
    }

    @Test("No answer in a TestFlight build that was verified on an earlier launch: TestFlight features stay on")
    func noAnswerWithStoredSandbox() throws {
        let result = try settled([(.sandbox, Self.testFlightReceipt), (nil, Self.testFlightReceipt)])
        #expect(result == [.sandbox, .sandbox])
        #expect(offered(result.last))
    }

    @Test("No answer with nothing stored: TestFlight features stay off")
    func noAnswerNothingStored() throws {
        let result = try settled([(nil, Self.testFlightReceipt)])
        #expect(result == [.unknown])
        #expect(!offered(result.last))
    }

    @Test("A fresh App Store answer replaces a stored TestFlight one, and is what a later launch with no answer uses")
    func freshProductionOverridesStoredSandbox() throws {
        let result = try settled([(.sandbox, Self.testFlightReceipt), (.production, Self.appStoreReceipt), (nil, Self.appStoreReceipt)])
        #expect(result == [.sandbox, .production, .production])
        #expect(!offered(result[1]))
        #expect(!offered(result[2]))
    }

    @Test("A fresh TestFlight answer replaces a stored App Store one")
    func freshSandboxOverridesStoredProduction() throws {
        let result = try settled([(.production, Self.appStoreReceipt), (.sandbox, Self.testFlightReceipt), (nil, Self.testFlightReceipt)])
        #expect(result == [.production, .sandbox, .sandbox])
    }

    @Test("The App Store build installed over a TestFlight one, with no answer: the stored TestFlight answer is not used, on this launch or a later one")
    func appStoreBuildOverTestFlight() throws {
        let result = try settled([
            (.sandbox, Self.testFlightReceipt), (nil, Self.appStoreReceipt), (nil, Self.appStoreReceipt), (nil, Self.testFlightReceipt),
        ])
        #expect(result == [.sandbox, .unknown, .unknown, .unknown])
        #expect(!offered(result[1]))
    }

    @Test("A stored TestFlight answer is not used when the receipt's name isn't known or isn't TestFlight's")
    func storedSandboxNeedsTheTestFlightReceipt() throws {
        for receipt in [nil, "", "Receipt", "sandboxReceipt.bak"] {
            let result = try settled([(.sandbox, Self.testFlightReceipt), (nil, receipt)])
            #expect(result == [.sandbox, .unknown])
        }
    }

    @Test("An unverified answer never turns TestFlight features on, even with a stored TestFlight answer")
    func unverifiedWithStoredSandbox() throws {
        let result = try settled([(.sandbox, Self.testFlightReceipt), (.unknown, Self.testFlightReceipt)])
        #expect(result == [.sandbox, .unknown])
        #expect(!offered(result.last))
    }

    @Test("An unverified answer doesn't erase the stored one: a later launch with no answer still uses it")
    func unverifiedKeepsTheStoredAnswer() throws {
        let result = try settled([(.sandbox, Self.testFlightReceipt), (.unknown, Self.testFlightReceipt), (nil, Self.testFlightReceipt)])
        #expect(result == [.sandbox, .unknown, .sandbox])
    }

    @Test("A stored App Store answer never offers TestFlight features, whatever the receipt's name")
    func storedProductionNeverOffers() throws {
        for receipt in [Self.appStoreReceipt, Self.testFlightReceipt, nil] {
            let result = try settled([(.production, Self.appStoreReceipt), (nil, receipt)])
            #expect(result == [.production, .production])
            #expect(!offered(result.last))
        }
    }

    @Test("An unverified answer is never stored")
    func unverifiedIsNotStored() throws {
        let result = try settled([(.unknown, Self.testFlightReceipt), (nil, Self.testFlightReceipt)])
        #expect(result == [.unknown, .unknown])
    }
}

/// Both rules together, as `resolveEnvironment()` applies them: the saved answer across launches, then what one launch
/// keeps (#994). Each launch is a new `Resolved` on the same defaults suite.
@Suite("Demo signal availability: launches, one after another")
struct DemoSignalLaunchesTests {
    typealias Answer = (fresh: DistributionEnvironment?, receipt: String?)
    static let testFlight = DemoSignalLastVerifiedTests.testFlightReceipt
    static let appStore = DemoSignalLastVerifiedTests.appStoreReceipt

    /// Feeds each launch its answers in order (nil: StoreKit couldn't answer) and returns what each launch kept at its end.
    private func kept(launches: [[Answer]]) throws -> [DistributionEnvironment?] {
        let suite = "DemoSignalLaunchesTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        return launches.map { answers in
            let resolved = DemoSignalAvailability.Resolved()
            for answer in answers {
                let returned = DemoSignalAvailability.settle(answer.fresh, receiptName: answer.receipt, defaults: defaults, into: resolved)
                #expect(returned == resolved.environment)
            }
            return resolved.environment
        }
    }

    private func offered(_ environment: DistributionEnvironment?) -> Bool {
        DemoSignalAvailability.isAvailable(isDebugBuild: false, environment: environment)
    }

    @Test("A TestFlight build verified online, then opened with no network: TestFlight features are on in both launches")
    func testFlightThenOffline() throws {
        let result = try kept(launches: [[(.sandbox, Self.testFlight)], [(nil, Self.testFlight), (nil, Self.testFlight)]])
        #expect(result == [.sandbox, .sandbox])
        #expect(offered(result[1]))
    }

    @Test("A first launch ever with no network: TestFlight features stay off until StoreKit answers")
    func firstLaunchOffline() throws {
        let result = try kept(launches: [[(nil, Self.testFlight)], [(nil, Self.testFlight), (.sandbox, Self.testFlight)]])
        #expect(result == [.unknown, .sandbox])
        #expect(!offered(result[0]))
    }

    @Test("The App Store build installed over a TestFlight one and opened with no network: no TestFlight features")
    func appStoreBuildOverTestFlightOffline() throws {
        let result = try kept(launches: [[(.sandbox, Self.testFlight)], [(nil, Self.appStore)], [(nil, Self.appStore)]])
        #expect(result == [.sandbox, .unknown, .unknown])
        #expect(!offered(result[1]))
        #expect(!offered(result[2]))
    }

    @Test("A launch that began on the saved TestFlight answer takes a verified App Store answer when it comes, and later launches keep it")
    func savedSandboxThenVerifiedProduction() throws {
        let result = try kept(launches: [
            [(.sandbox, Self.testFlight)], [(nil, Self.testFlight), (.production, Self.appStore)], [(nil, Self.appStore)],
        ])
        #expect(result == [.sandbox, .production, .production])
        #expect(!offered(result[1]))
        #expect(!offered(result[2]))
    }

    @Test("Only unverified answers, in every launch: TestFlight features never come on")
    func onlyUnverified() throws {
        let result = try kept(launches: [[(.unknown, Self.testFlight)], [(.unknown, Self.testFlight), (nil, Self.testFlight)]])
        #expect(result == [.unknown, .unknown])
    }
}
