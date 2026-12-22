@testable import Recording
import Testing

/// "Let other apps play while recording" (#1486) is offered in Debug and TestFlight builds, never the App Store build,
/// until Eric has recorded a Take with a second app playing over the same USB route on a device.
@Suite("Shared recording availability")
struct SharedRecordingAvailabilityTests {
    @Test("It is at the Debug + TestFlight level (#1486)")
    func level() {
        #expect(SharedRecordingAvailability.level == .debugAndTestFlight)
    }

    @Test("Debug builds offer it whatever the environment, even before it is known")
    func debugBuild() {
        for environment: DistributionEnvironment? in [nil, .unknown, .sandbox, .production] {
            #expect(SharedRecordingAvailability.isAvailable(isDebugBuild: true, environment: environment))
        }
    }

    @Test("TestFlight (sandbox) builds offer it")
    func testFlightBuild() {
        #expect(SharedRecordingAvailability.isAvailable(isDebugBuild: false, environment: .sandbox))
    }

    @Test("The App Store (production) build does not")
    func appStoreBuild() {
        #expect(!SharedRecordingAvailability.isAvailable(isDebugBuild: false, environment: .production))
    }

    @Test("A Release build whose environment is unknown or not yet answered does not")
    func unknownEnvironment() {
        #expect(!SharedRecordingAvailability.isAvailable(isDebugBuild: false, environment: nil))
        #expect(!SharedRecordingAvailability.isAvailable(isDebugBuild: false, environment: .unknown))
    }
}

/// Which audio session a get-ready opens (#1486): today's record-only session, the shared one that lets other apps play,
/// or the Debug headphone monitor experiment (#233).
@Suite("Recording session kind")
struct RecordingSessionKindTests {
    @Test("With the setting off, not Pro, or not available, it is exactly today's session", arguments: [false, true])
    func todaysSession(monitorExperiment: Bool) {
        let today: RecordingSessionKind = monitorExperiment ? .monitor : .standard
        for isPro in [false, true] {
            for isAvailable in [false, true] {
                for letOthersPlay in [false, true] where !(isPro && isAvailable && letOthersPlay) {
                    #expect(RecordingSessionKind.choose(
                        isPro: isPro, isAvailable: isAvailable, letOthersPlay: letOthersPlay,
                        monitorExperiment: monitorExperiment) == today)
                }
            }
        }
    }

    @Test("Pro, available and on: the shared session")
    func shared() {
        #expect(RecordingSessionKind.choose(isPro: true, isAvailable: true, letOthersPlay: true, monitorExperiment: false) == .shared)
    }

    @Test("With the monitor experiment on as well, the monitor experiment wins")
    func monitorWins() {
        #expect(RecordingSessionKind.choose(isPro: true, isAvailable: true, letOthersPlay: true, monitorExperiment: true) == .monitor)
    }

    @Test("A get-ready during a Take (a media-services reset) keeps the Take's session, whatever the plan or rule now says",
          arguments: [RecordingSessionKind.standard, .shared, .monitor])
    func keptDuringATake(kept: RecordingSessionKind) {
        for isPro in [false, true] {
            for isAvailable in [false, true] {
                for letOthersPlay in [false, true] {
                    for monitorExperiment in [false, true] {
                        #expect(RecordingSessionKind.forGetReady(
                            isRecording: true, kept: kept, isPro: isPro, isAvailable: isAvailable,
                            letOthersPlay: letOthersPlay, monitorExperiment: monitorExperiment) == kept)
                    }
                }
            }
        }
    }

    @Test("Between Takes a get-ready chooses afresh")
    func betweenTakes() {
        #expect(RecordingSessionKind.forGetReady(
            isRecording: false, kept: .standard, isPro: true, isAvailable: true, letOthersPlay: true, monitorExperiment: false) == .shared)
        #expect(RecordingSessionKind.forGetReady(
            isRecording: false, kept: .shared, isPro: false, isAvailable: true, letOthersPlay: true, monitorExperiment: false) == .standard)
    }
}
