import Foundation
import MixerLink
@testable import Recording
import Testing

/// Who sees auto-gain (#155) and clip protection (#448), and why auto-gain can't run (#554, PR 10). One table of
/// literal answers, for each build kind and each Mixer session state. Auto-gain: every build (Eric, 2026-10-29). Clip
/// protection: Debug and TestFlight builds, after Eric's live XR18 test (2026-10-14); never the App Store, and off until
/// switched on.
@MainActor
@Suite("Mixer gain: availability and the offer")
struct MixerGainAvailabilityTests {
    enum Build: String, CaseIterable {
        /// `releaseBeforeStoreKit`: a TestFlight or App Store build whose StoreKit answer hasn't arrived yet.
        case debug, testFlight, appStore, releaseBeforeStoreKit
        var isDebugBuild: Bool { self == .debug }
        /// What StoreKit says the build came through: TestFlight is the sandbox, the App Store production; a Debug build
        /// run from Xcode has no App Store environment.
        var environment: DistributionEnvironment? {
            switch self {
            case .debug: .unknown
            case .testFlight: .sandbox
            case .appStore: .production
            case .releaseBeforeStoreKit: nil
            }
        }
        var seesAutoGain: Bool { true }
        var seesClipProtection: Bool { self == .debug || self == .testFlight }
        /// X32 auto-gain stays in Debug and TestFlight: tested live only on an XR18 (#494).
        var setsX32Gain: Bool { self == .debug || self == .testFlight }
    }

    /// The Mixer session and recorder states the record screen meets.
    enum Scenario: String, CaseIterable {
        case nothingReady, evo4Ready, xr18ReadyNoLink, xr18Connecting, xr18Linked, xr18LinkedRecording, xr18LinkedNoGain,
             x32ReadyXR18Linked, x32Linked, xr18LinkedTwoXR18s, xr18LinkedTwoXR18sCheckOff

        var isRecording: Bool { self == .xr18LinkedRecording }

        /// Whether the Gain button shows in a Debug build: while an X Air or X32 is Ready.
        var offeredInDebug: Bool {
            switch self {
            case .nothingReady, .evo4Ready: false
            default: true
            }
        }

        /// Why auto-gain can't run in this build; nil when it can.
        func whyNot(in build: Build) -> AutoGainAvailability.Unavailable? {
            switch self {
            case .nothingReady, .evo4Ready, .xr18ReadyNoLink: .noMixerLink
            case .xr18Connecting: .connecting
            case .xr18Linked: nil
            case .xr18LinkedRecording: .takeRunning
            case .xr18LinkedNoGain: .cantSetGain
            case .x32ReadyXR18Linked: .otherMixerLinked("FOH (XR18)")
            case .x32Linked: build.setsX32Gain ? nil : .cantSetGain
            case .xr18LinkedTwoXR18s: .pickUSBMixer(2)
            // USBMixerCheckAvailability off, as in the App Store build: as before #1018.
            case .xr18LinkedTwoXR18sCheckOff: nil
            }
        }

        /// A session in this state, built as the app builds it (`MixerSearch.session`) with every-network search off,
        /// as in the App Store build. `release` lets a held Mixer answer; call it when done.
        @MainActor func session() async throws -> (MixerSession, release: () -> Void) {
            let (session, _, release) = try await sessionAndLink(everyNetwork: false)
            return (session, release)
        }

        /// A session in this state, and its Link, with every-network search (#92) on or off. Rule off, the other XR18
        /// answers on the one network, unbound; rule on, on a named network ("en0") in the plan. The every-network plan
        /// is never asked with the rule off, nor the one network with it on.
        @MainActor func sessionAndLink(everyNetwork: Bool) async throws -> (MixerSession, MixerLinkController, release: () -> Void) {
            let control = FakeGainControl(gainDb: [1: 0], channelOfUSB: [1: 1])
            let driver = LinkedMixerDriver(model: self == .x32Linked ? "X32" : "XR18", gainControl: self == .xr18LinkedNoGain ? nil : control,
                                           holdsIdentify: self == .xr18Connecting)
            let link = MixerLinkController(makeDriver: { _, _ in driver })
            let store = UserDefaults(suiteName: "MixerGainAvailabilityTests-\(UUID().uuidString)")!
            // Another XR18 answers on the network only in the two-XR18 rows (#1018); elsewhere there's no network to ask.
            // The USB Mixer check is on only in `xr18LinkedTwoXR18s`; off elsewhere, as in the App Store build.
            let twoXR18s = self == .xr18LinkedTwoXR18s || self == .xr18LinkedTwoXR18sCheckOff
            let checking = self == .xr18LinkedTwoXR18s
            let mon = MixerIdentity(networkName: "MON", model: "XR18", firmware: "1.22")
            let range = ScanRange(address: "10.0.0.2", netmask: "255.255.255.0")!
            let en0 = NetworkInterface(name: "en0", kind: .wifi, address: "10.0.0.2", netmask: "255.255.255.0", label: "Wi-Fi")
            let session = MixerSearch.session(
                link: link, store: store, everyNetwork: { everyNetwork }, checksUSBMixer: { checking },
                everyNetworkPlan: {
                    if !everyNetwork { Issue.record("The every-network plan was asked with the rule off") }
                    return twoXR18s ? ScanPlan(networks: [ScanNetwork(interface: en0, range: range)]) : ScanPlan()
                },
                oneNetwork: {
                    if everyNetwork { Issue.record("The one network was read with the rule on") }
                    return twoXR18s ? range : nil
                },
                scanEveryNetwork: { _ in [FoundMixer(host: "10.0.0.21", identity: mon, interface: en0)] },
                scanOneNetwork: { _ in [FoundMixer(host: "10.0.0.21", identity: mon)] })
            switch self {
            case .nothingReady:
                break
            case .evo4Ready:
                await session.ready(interfaceName: "EVO 4", usbChannelCount: 2)
            case .xr18ReadyNoLink:
                await session.ready(interfaceName: "XR18", usbChannelCount: 18)
            case .xr18Connecting:
                await session.ready(interfaceName: "XR18", usbChannelCount: 18)
                Task { await link.connect(to: "10.0.0.20", usbChannelCount: 18) }
                do {
                    try await waitUntil { if case .connecting = link.status { true } else { false } }
                } catch {
                    driver.release()
                    throw error
                }
            case .xr18Linked, .xr18LinkedRecording, .xr18LinkedNoGain, .xr18LinkedTwoXR18s, .xr18LinkedTwoXR18sCheckOff:
                await session.ready(interfaceName: "XR18", usbChannelCount: 18)
                session.address = "10.0.0.20"
                await session.connect()
            case .x32ReadyXR18Linked:
                await session.ready(interfaceName: "XR18", usbChannelCount: 18)
                session.address = "10.0.0.20"
                await session.connect()
                await session.ready(interfaceName: "X-USB", usbChannelCount: 32)
            case .x32Linked:
                await session.ready(interfaceName: "X-USB", usbChannelCount: 32)
                session.address = "10.0.0.30"
                await session.connect()
            }
            return (session, link, driver.release)
        }
    }

    nonisolated static let table: [(Build, Scenario)] = Build.allCases.flatMap { build in Scenario.allCases.map { (build, $0) } }

    @Test("Who sees what: auto-gain everywhere, clip protection in Debug and TestFlight only",
          arguments: Build.allCases)
    func whoSeesWhat(build: Build) {
        let expected: [Build: (autoGain: Bool, clipProtection: Bool)] =
            [.debug: (true, true), .testFlight: (true, true), .appStore: (true, false), .releaseBeforeStoreKit: (true, false)]
        let mixerGain = MixerGain()
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }

        #expect(AutoGainAvailability.isAvailable(isDebugBuild: build.isDebugBuild, environment: build.environment)
                == expected[build]!.autoGain)
        #expect(mixerGain.offersClipProtection == expected[build]!.clipProtection)
    }

    // MARK: Mixer gain answers the same table from its inputs.

    @Test("Mixer gain: the Gain button shows in every build while an X Air or X32 is Ready, and says why it can't run",
          arguments: table)
    func mixerGainAutoGain(build: Build, scenario: Scenario) async throws {
        let (mixer, release) = try await scenario.session()
        defer { release() }
        let mixerGain = MixerGain()
        mixerGain.mixer = mixer
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }
        mixerGain.isRecording = { scenario.isRecording }

        #expect(mixerGain.offersAutoGain == (build.seesAutoGain && scenario.offeredInDebug))
        #expect(mixerGain.autoGainUnavailable == scenario.whyNot(in: build))
    }

    // MARK: The session the app builds (`MixerSearch.session`), every-network search off and on (#92).

    @Test("App Store search (every network off): the #1018 check works as before, and no Link is held to a network",
          arguments: Scenario.allCases)
    func appStoreSearch(scenario: Scenario) async throws {
        let (mixer, link, release) = try await scenario.sessionAndLink(everyNetwork: false)
        defer { release() }
        let mixerGain = MixerGain()
        mixerGain.mixer = mixer
        mixerGain.isDebugBuild = false
        mixerGain.environment = { .sandbox }
        mixerGain.isRecording = { scenario.isRecording }

        #expect(mixerGain.autoGainUnavailable == scenario.whyNot(in: .testFlight))
        #expect(link.interfaceName == nil)
        if scenario == .xr18LinkedTwoXR18s { #expect(mixerGain.autoGainUnavailable == .pickUSBMixer(2)) }
        if scenario == .xr18LinkedTwoXR18sCheckOff { #expect(mixerGain.autoGainUnavailable == nil) }
    }

    @Test("Every network on: another XR18 on a named network still asks for the USB one (#1018), and with the check off it doesn't")
    func everyNetworkSearch() async throws {
        for scenario in [Scenario.xr18LinkedTwoXR18s, .xr18LinkedTwoXR18sCheckOff, .xr18Linked] {
            let (mixer, _, release) = try await scenario.sessionAndLink(everyNetwork: true)
            defer { release() }
            let mixerGain = MixerGain()
            mixerGain.mixer = mixer
            mixerGain.isDebugBuild = false
            mixerGain.environment = { .sandbox }

            #expect(mixerGain.autoGainUnavailable == scenario.whyNot(in: .testFlight), "\(scenario)")
        }
    }

    @Test("Mixer gain: on Free auto-gain says it's Pro, but Undo of an earlier run is locked only by what locks it on Pro (#1017)",
          arguments: table)
    func undoIsNotPro(build: Build, scenario: Scenario) async throws {
        let (mixer, release) = try await scenario.session()
        defer { release() }
        let mixerGain = MixerGain()
        mixerGain.mixer = mixer
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }
        mixerGain.isRecording = { scenario.isRecording }
        mixerGain.allowsAutoGain = { false }

        let pro: AutoGainAvailability.Unavailable = scenario.isRecording ? .takeRunning : .needsPro
        #expect(mixerGain.autoGainUnavailable == pro)
        #expect(mixerGain.undoUnavailable == scenario.whyNot(in: build))
    }

    @Test("Mixer gain: a run on a linked X32 starts only where X32 auto-gain is allowed, not just behind the sheet's buttons",
          arguments: Build.allCases)
    func x32RunGuarded(build: Build) async throws {
        let (mixer, release) = try await Scenario.x32Linked.session()
        defer { release() }
        var sessionsMade = 0
        let mixerGain = MixerGain(makeSession: { _ in sessionsMade += 1; return nil })
        mixerGain.mixer = mixer
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }

        await mixerGain.run([1])
        #expect((sessionsMade == 1) == build.setsX32Gain)
    }

    @Test("Mixer gain: no Mixer session, so no Gain button and no Mixer Link", arguments: Build.allCases)
    func mixerGainWithoutASession(build: Build) {
        let mixerGain = MixerGain()
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }

        #expect(!mixerGain.offersAutoGain)
        #expect(mixerGain.autoGainUnavailable == .noMixerLink)
    }

    @Test("Mixer gain: clip protection is offered, and protects a Take when switched on, in Debug and TestFlight builds",
          arguments: Build.allCases)
    func mixerGainClipProtection(build: Build) {
        let mixerGain = MixerGain()
        mixerGain.isDebugBuild = build.isDebugBuild
        mixerGain.environment = { build.environment }
        let control = FakeGainControl(gainDb: [1: 30], channelOfUSB: [1: 1])
        mixerGain.makeProtection = { queue in ClipProtection(control: control, sampleRate: 48_000, queue: queue) }
        mixerGain.isClipProtectionOn = { true }

        #expect(mixerGain.offersClipProtection == build.seesClipProtection)
        mixerGain.handle(.takeStarted(take: 1))
        #expect((mixerGain.protection != nil) == build.seesClipProtection)
        mixerGain.handle(.takeEnded(TakeEnd(take: 1, reason: .stopped)))
    }
}
