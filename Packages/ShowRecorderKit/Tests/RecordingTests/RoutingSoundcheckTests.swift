import AudioIO
import Foundation
import MixerLink
@testable import Recording
import Testing

/// The routing check in the Soundcheck (#1400): with the rule on, the USB Channels step is judged from the Mixer's USB
/// routing as well as the test Take's signal, and the check's rows and problems are handed to its screen.
@Suite("Routing check in the Soundcheck")
struct RoutingSoundcheckTests {
    static let mainMix = RoutingCheck.judge(.xAir(XAirUSBRouting(sends: Dictionary(uniqueKeysWithValues: (1...18).map {
        ($0, XAirUSBRouting.Send(source: $0 % 2 == 1 ? 36 : 37, tap: 10))
    }))))

    @Test("Channels: a routing with a problem fails with it, and says how many more the routing check lists")
    func routingProblem() {
        let step = Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 18), routing: Self.mainMix)
        #expect(step == .init(kind: .channels, passed: false, message: "USB 1-18 all carry the main mix. For a multitrack, each should carry one input."))
        var post = XAirUSBRouting.standard(lastTwo: .inputs)
        post.sends[5] = .init(source: 4, tap: 10)
        post.sends[3] = .init(source: 26, tap: 0)
        let two = Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 18),
                                           routing: RoutingCheck.judge(.xAir(post)))
        #expect(two.message == "USB 5 is taken after the fader, so muting the channel mutes the recording. The routing check lists 1 more.")
    }

    @Test("Channels: an X32 routing that can't be checked yet doesn't pass")
    func cantCheckFails() {
        let report = RoutingCheck.judge(.x32(X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 20])), localInputs: 32)
        let step = Soundcheck.judgeChannels(usbChannelCount: 32, expected: 32, signal: TakeSignal(recorded: 32, withSignal: 24), routing: report)
        #expect(!step.passed)
        #expect(step.message == "USB 25-32: can't check on X32 yet whether they carry the main mix or are taken after the fader.")
    }

    @Test("Channels: a standard routing with signal passes and says so")
    func routingFine() {
        let step = Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 12),
                                            routing: RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs))))
        #expect(step == .init(kind: .channels, passed: true, message: "18 USB Channels, 12 with signal. The routing check found nothing wrong."))
    }

    @Test("Channels: the pass claims only what the check found, also with the main mix on the last two, or a 16-input X32")
    func routingFineClaimsOnlyWhatWasChecked() {
        let mainMix = Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 18),
                                               routing: RoutingCheck.judge(.xAir(.standard(lastTwo: .mainMix)), lastTwo: .mainMix))
        #expect(mainMix == .init(kind: .channels, passed: true, message: "18 USB Channels, 18 with signal. The routing check found nothing wrong."))
        let compact = RoutingCheck.judge(.x32(.standard()), localInputs: 16)
        #expect(compact.problems.isEmpty && compact.cantCheck.isEmpty)
        let x32 = Soundcheck.judgeChannels(usbChannelCount: 32, expected: 32, signal: TakeSignal(recorded: 32, withSignal: 16), routing: compact)
        #expect(x32 == .init(kind: .channels, passed: true, message: "32 USB Channels, 16 with signal. The routing check found nothing wrong."))
    }

    @Test("Channels: a routing with only notes passes, says them instead of the all-clear, and isn't fine-and-silent about them")
    func routingNotesPass() {
        let pre = RoutingCheck.judge(.xAir(XAirUSBRouting(sends: Dictionary(uniqueKeysWithValues: (1...18).map {
            ($0, XAirUSBRouting.Send(source: $0 - 1, tap: 8))
        }))))
        #expect(pre.isFine)
        let step = Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 12), routing: pre)
        #expect(step == .init(kind: .channels, passed: true, message: "18 USB Channels, 12 with signal. USB 1-18 use the PRE tap; the standard is AIN."))
        let x32 = RoutingCheck.judge(.x32(X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 29],
                                                         userOuts: Dictionary(uniqueKeysWithValues: (25...32).map { ($0, $0) }))), localInputs: 32)
        let x32Step = Soundcheck.judgeChannels(usbChannelCount: 32, expected: 32, signal: TakeSignal(recorded: 32, withSignal: 32), routing: x32)
        #expect(x32Step.passed)
        #expect(x32Step.message == "32 USB Channels, 32 with signal. USB 25-32 go through user outs 25-32; the standard takes Local In 25-32 directly.")
        #expect(RoutingCheck.allClear(pre) == nil)
        #expect(RoutingCheck.allClear(RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs)))) == "The routing check found nothing wrong.")
        #expect(RoutingCheck.notesHeading == "Differs from the standard, but records fine")
    }

    @Test("Channels: no audio interface, or fewer USB Channels than the Mixer sends, still come first; no signal still fails")
    func interfaceFirst() {
        #expect(Soundcheck.judgeChannels(usbChannelCount: 0, expected: 18, signal: nil, routing: Self.mainMix).message
            == "No audio interface is Ready. Choose the Mixer's audio interface in Settings.")
        #expect(Soundcheck.judgeChannels(usbChannelCount: 2, expected: 18, signal: nil, routing: Self.mainMix).message.hasPrefix("The input sends 2 USB Channels"))
        let fine = RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs)))
        #expect(Soundcheck.judgeChannels(usbChannelCount: 18, expected: 18, signal: TakeSignal(recorded: 18, withSignal: 0), routing: fine).message
            == "No signal on any USB Channel. Play something through the Mixer and check its USB routing.")
    }

    @Test("The check's names are the Mixer's, only for USB Channels it named")
    func names() {
        let sources = [Source(name: "Kick", color: .off), .fallback(usbChannel: 2), Source(name: "Snare", color: .off)]
        #expect(RoutingCheck.names(from: sources) == [1: "Kick", 3: "Snare"])
    }

    @Test("Each Mixer family's recording guide, and the guides page for anything else")
    func guideSlugs() {
        #expect(RoutingCheck.guideSlug(for: .xAir) == "xr18")
        #expect(RoutingCheck.guideSlug(for: .x32) == "x32")
        #expect(RoutingCheck.guideSlug(for: .wing) == "wing")
        #expect(RoutingCheck.guideSlug(for: nil) == nil)
    }

    @Test("An M32 gets its own recording guide; an X32 of any size gets the X32's")
    func guideSlugM32() {
        #expect(RoutingCheck.guideSlug(for: .x32, model: "M32") == "m32")
        #expect(RoutingCheck.guideSlug(for: .x32, model: "M32R") == "m32")
        #expect(RoutingCheck.guideSlug(for: .x32, model: "X32RACK") == "x32")
        #expect(RoutingCheck.guideSlug(for: .x32, model: nil) == "x32")
        #expect(RoutingCheck.guideSlug(for: .xAir, model: "XR18") == "xr18")
    }

    @Test("A routing read keeps the Mixer it came from, and a Mixer Link that moves during the read gives no routing")
    @MainActor
    func readKeepsItsMixer() async {
        let routing = USBSendRouting.xAir(.standard(lastTwo: .inputs))
        let same = await RoutingCheck.read({ .routing(routing) }, mixerName: { "FOH · XR18" })
        #expect(same.reading == .routing(routing))
        #expect(same.mixer == "FOH · XR18")
        var name = "FOH · XR18"
        let moved = await RoutingCheck.read({ name = "MON · XR18"; return .routing(routing) }, mixerName: { name })
        #expect(moved.reading == .unreadable("The Mixer Link moved to another Mixer while the routing was being read. Run the check again."))
        #expect(moved.mixer == "MON · XR18")
    }

    @Test("A run reads the routing after the test Take, never during it, judges the step with it and hands the check over")
    @MainActor
    func runReadsRoutingAfterTheTake() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SoundcheckRouting-\(UUID().uuidString)")
        let audio = FakeAudioDevice(inputChannelCount: 2)
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay }, destinationCheckInterval: nil)
        try recorder.getReady(audio)
        let feeding = Task { @MainActor in
            while !Task.isCancelled {
                audio.deliver([[Float](repeating: 0.5, count: 480), [Float](repeating: 0, count: 480)])
                try? await Task.sleep(for: .milliseconds(5))
            }
        }
        defer { feeding.cancel() }

        var recordingWhenRead: Bool?
        var handed: RoutingCheck.Outcome?
        let steps = await Soundcheck.run(
            sequencer: TakeSequencer(recorder: recorder, devices: FakeInputDevices(), capsAt48k: { false }), mixer: .notLinked,
            sources: [Source(name: "Kick", color: .off), .fallback(usbChannel: 2)], expectedUSBChannels: nil, driveChosen: false,
            takeLength: .milliseconds(300),
            mixerName: { "FOH · XR18" },
            readRouting: {
                recordingWhenRead = recorder.isRecording
                return .routing(.xAir(XAirUSBRouting(sends: [1: .init(source: 0, tap: 0), 2: .init(source: 36, tap: 8)])))
            },
            routing: { handed = $0 })

        #expect(recordingWhenRead == false)
        let channels = try #require(steps.first { $0.kind == .channels })
        #expect(channels == .init(kind: .channels, passed: false, message: "USB 2 carries the main mix. For a multitrack, it should carry one input."))
        let outcome = try #require(handed)
        #expect(outcome.reading == .routing(.xAir(XAirUSBRouting(sends: [1: .init(source: 0, tap: 0), 2: .init(source: 36, tap: 8)]))))
        #expect(outcome.report?.rows.map(\.label) == ["USB 1 ← Ch 1 Kick", "USB 2 ← Main L"])
        #expect(outcome.report?.rows.map(\.hadSignal) == [true, false])
        #expect(outcome.signalRows.map(\.hadSignal) == [true, false])
        #expect(outcome.mixer == "FOH · XR18")
    }

    @Test("Without the rule, a run reads no routing and the step is judged as before")
    @MainActor
    func runWithoutRouting() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SoundcheckNoRouting-\(UUID().uuidString)")
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay }, destinationCheckInterval: nil)
        var handed = false
        let steps = await Soundcheck.run(sequencer: TakeSequencer(recorder: recorder, devices: FakeInputDevices(), capsAt48k: { false }), mixer: nil,
                                         sources: [], expectedUSBChannels: nil, driveChosen: false, routing: { _ in handed = true })
        #expect(steps.map(\.kind) == [.channels])
        #expect(!handed)
    }
}
