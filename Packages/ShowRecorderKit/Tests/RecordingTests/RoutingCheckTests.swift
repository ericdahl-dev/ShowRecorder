import MixerLink
@testable import Recording
import Testing

/// The routing check (#1400): what each USB Channel carries, as the Mixer reports it, and what's wrong with that for a
/// multitrack, in plain words. Pure judges over a `USBSendRouting` snapshot, as the Soundcheck's are.
@Suite("Routing check")
struct RoutingCheckTests {
    /// An X Air routing from [USB Channel: (source, tap)], in the Mixer's own numbers.
    static func xAir(_ sends: [Int: (Int, Int)]) -> USBSendRouting {
        .xAir(XAirUSBRouting(sends: sends.mapValues { XAirUSBRouting.Send(source: $0.0, tap: $0.1) }))
    }

    /// The X Air standard routing with some sends changed.
    static func xAirStandard(lastTwo: LastTwoUSBChannels = .inputs, changing changes: [Int: (Int, Int)]) -> USBSendRouting {
        var routing = XAirUSBRouting.standard(lastTwo: lastTwo)
        for (usb, send) in changes { routing.sends[usb] = XAirUSBRouting.Send(source: send.0, tap: send.1) }
        return .xAir(routing)
    }

    // X Air source numbers: 36-37 main L/R, 26 bus 1. Taps: 0 AIN, 4 PREEQ, 8 PRE, 9 PRE+M, 10 POST.

    @Test("X Air: the standard routing has no problems, with either choice for USB 17-18", arguments: [LastTwoUSBChannels.inputs, .mainMix])
    func xAirStandardIsFine(lastTwo: LastTwoUSBChannels) {
        let report = RoutingCheck.judge(.xAir(.standard(lastTwo: lastTwo)), lastTwo: lastTwo)
        #expect(report.problems.isEmpty)
        #expect(report.cantCheck.isEmpty)
        #expect(report.isFine)
        #expect(report.rows.map(\.usbChannel) == Array(1...18))
        #expect(report.rows[0].label == "USB 1 ← Ch 1")
        #expect(report.rows[16].label == (lastTwo == .inputs ? "USB 17 ← Aux in L" : "USB 17 ← Main L"))
        #expect(report.rows[17].label == (lastTwo == .inputs ? "USB 18 ← Aux in R" : "USB 18 ← Main R"))
    }

    @Test("X32: the standard routing has no problems, whether or not the model's input count is known", arguments: [32, nil] as [Int?])
    func x32StandardIsFine(localInputs: Int?) {
        let report = RoutingCheck.judge(.x32(.standard()), localInputs: localInputs)
        #expect(report.problems.isEmpty)
        #expect(report.cantCheck.isEmpty)
        #expect(report.isFine)
        #expect(report.rows.map(\.usbChannel) == Array(1...32))
        #expect(report.rows[0].label == "USB 1 ← Local In 1")
        #expect(report.rows[31].label == "USB 32 ← Local In 32")
        #expect(report.rows.allSatisfy { !$0.isEmptySocket })
    }

    @Test("A routing with nothing read isn't fine: there is nothing to judge")
    func emptyRoutingIsNotFine() {
        #expect(!RoutingCheck.judge(.xAir(XAirUSBRouting())).isFine)
        #expect(!RoutingCheck.judge(.x32(X32CardRouting())).isFine)
    }

    @Test("Each row says what the USB Channel carries, with the channel's name from the Mixer when it has one")
    func rowLabels() {
        let report = RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs)), names: [1: "Kick", 5: "OH L"])
        #expect(report.rows[0].label == "USB 1 ← Ch 1 Kick")
        #expect(report.rows[1].label == "USB 2 ← Ch 2")
        #expect(report.rows[4].label == "USB 5 ← Ch 5 OH L")
        #expect(RoutingCheck.judge(Self.xAirStandard(changing: [3: (26, 0), 4: (19, 0), 7: (32, 0)])).rows.map(\.label)[2...6]
            == ["USB 3 ← Bus 1", "USB 4 ← FX 1 return R", "USB 5 ← Ch 5", "USB 6 ← Ch 6", "USB 7 ← FX send 1"])
        let x32 = X32CardRouting(cardBlocks: [0: 4, 1: 20, 2: 16, 3: 29], userOuts: [25: 0, 26: 161, 27: 207, 28: 1, 29: 0, 30: 0, 31: 0, 32: 0])
        let labels = RoutingCheck.judge(.x32(x32)).rows.map(\.label)
        #expect(labels[0] == "USB 1 ← AES50 A 1")
        #expect(labels[8] == "USB 9 ← Output 1")
        #expect(labels[16] == "USB 17 ← Card input 1")
        #expect(labels[24...27] == ["USB 25 ← Nothing", "USB 26 ← Aux in 1", "USB 27 ← Monitor L", "USB 28 ← Local In 1"])
    }

    @Test("Each row says whether it had signal in the test Take, and nothing when that isn't known")
    func rowSignal() {
        let known = RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs)), withSignal: [1, 2])
        #expect(known.rows[0].hadSignal == true)
        #expect(known.rows[2].hadSignal == false)
        #expect(RoutingCheck.judge(.xAir(.standard(lastTwo: .inputs))).rows.allSatisfy { $0.hadSignal == nil })
    }

    // MARK: Main mix

    @Test("X Air: every USB Channel on the main mix, after the main fader, is one problem (the xr18-usb-main-mix scene)")
    func xAirAllMainMix() {
        let routing = Self.xAir(Dictionary(uniqueKeysWithValues: (1...18).map { ($0, ($0 % 2 == 1 ? 36 : 37, 10)) }))
        let report = RoutingCheck.judge(routing)
        #expect(report.problems == [.init(kind: .mainMix, usbChannels: Array(1...18),
                                          message: "USB 1-18 all carry the main mix. For a multitrack, each should carry one input.")])
        #expect(!report.isFine)
    }

    @Test("X Air: some USB Channels on the main mix are named, and not also called different from the standard")
    func xAirSomeMainMix() {
        let report = RoutingCheck.judge(Self.xAirStandard(changing: [3: (36, 8), 4: (37, 8), 5: (36, 8), 6: (37, 8), 9: (36, 0)]))
        #expect(report.problems == [.init(kind: .mainMix, usbChannels: [3, 4, 5, 6, 9],
                                          message: "USB 3-6 and 9 carry the main mix. For a multitrack, each should carry one input.")])
        let one = RoutingCheck.judge(Self.xAirStandard(changing: [3: (36, 0)]))
        #expect(one.problems.map(\.message) == ["USB 3 carries the main mix. For a multitrack, it should carry one input."])
    }

    @Test("X Air: the main mix on USB 17-18 is the standard when that is the choice, and a problem when the choice is the inputs")
    func xAirMainMixOnLastTwo() {
        let mainMix = RoutingCheck.judge(.xAir(.standard(lastTwo: .mainMix)), lastTwo: .mainMix)
        #expect(mainMix.problems.isEmpty)
        let inputs = RoutingCheck.judge(.xAir(.standard(lastTwo: .mainMix)), lastTwo: .inputs)
        #expect(inputs.problems == [.init(kind: .mainMix, usbChannels: [17, 18],
                                          message: "USB 17-18 carry the main mix. For a multitrack, each should carry one input.")])
    }

    // MARK: Nothing

    @Test("X32: card outputs 25-32 on user outs that are all OFF carry nothing (the x32-usb-upper-empty scene)")
    func x32UpperBlockCarriesNothing() {
        let routing = X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 29], userOuts: Dictionary(uniqueKeysWithValues: (25...32).map { ($0, 0) }))
        let report = RoutingCheck.judge(.x32(routing), localInputs: 32)
        #expect(report.problems == [.init(kind: .nothing, usbChannels: Array(25...32), message: "USB 25-32 carry nothing.")])
        #expect(!report.isFine)
        var one = routing
        one.userOuts = Dictionary(uniqueKeysWithValues: (25...32).map { ($0, $0) })
        one.userOuts[30] = 0
        #expect(RoutingCheck.judge(.x32(one)).problems.first == .init(kind: .nothing, usbChannels: [30], message: "USB 30 carries nothing."))
    }

    // MARK: After the fader, and following the mute

    @Test("X Air: USB 5 taken after the fader, and USB 6 following the mute, are each named (the xr18-usb-post-fader scene)")
    func xAirAfterFaderAndMute() {
        let report = RoutingCheck.judge(Self.xAirStandard(changing: [5: (4, 10), 6: (5, 9)]), names: [5: "OH L", 6: "OH R"])
        #expect(report.problems == [
            .init(kind: .afterFader, usbChannels: [5], message: "USB 5 is taken after the fader, so muting the channel mutes the recording."),
            .init(kind: .followsMute, usbChannels: [6], message: "USB 6 follows the channel's mute, so muting the channel mutes the recording."),
        ])
        #expect(report.rows[4].label == "USB 5 ← Ch 5 OH L")
        let several = RoutingCheck.judge(Self.xAirStandard(changing: [5: (4, 10), 6: (5, 10), 7: (6, 1), 8: (7, 3)]))
        #expect(several.problems.map(\.message) == [
            "USB 5-6 are taken after the fader, so muting a channel mutes its recording.",
            "USB 7-8 follow their channels' mutes, so muting a channel mutes its recording.",
        ])
    }

    @Test("X Air: the main mix on USB 17-18 taken after the main fader is named as that, not as a channel's fader")
    func xAirMainMixAfterMainFader() {
        let report = RoutingCheck.judge(Self.xAirStandard(lastTwo: .mainMix, changing: [17: (36, 10), 18: (37, 10)]), lastTwo: .mainMix)
        #expect(report.problems == [.init(kind: .afterFader, usbChannels: [17, 18],
                                          message: "USB 17-18 are taken after the main fader, so moving it changes the recording.")])
    }

    // MARK: Differences from the standard routing

    @Test("X Air: anything else off the standard routing is listed once, by USB Channel")
    func xAirDiffers() {
        // USB 3 from bus 1; USB 4 from channel 5 at AIN: the wrong input.
        let report = RoutingCheck.judge(Self.xAirStandard(changing: [3: (26, 0), 4: (4, 0)]))
        #expect(report.problems == [.init(kind: .differs, usbChannels: [3, 4],
                                          message: "USB 3-4 differ from the standard multitrack routing.")])
        #expect(RoutingCheck.judge(Self.xAirStandard(changing: [3: (26, 0)])).problems.map(\.message)
            == ["USB 3 differs from the standard multitrack routing."])
        // The wrong input at a pre-fader tap still differs, and isn't a note.
        let wrongAtPre = RoutingCheck.judge(Self.xAirStandard(changing: [4: (4, 8)]))
        #expect(wrongAtPre.problems.map(\.kind) == [.differs])
        #expect(wrongAtPre.notes.isEmpty)
    }

    // MARK: Notes: off the standard, but records fine

    @Test("X Air: the right input at a tap before the fader that doesn't follow the mute is a note, not a problem (PRE: the xr18-usb-pre-tap scene)",
          arguments: [(2, "IN"), (4, "PREEQ"), (6, "POSTEQ"), (8, "PRE")])
    func xAirPreFaderTapIsANote(tap: Int, name: String) {
        let all = RoutingCheck.judge(.xAir(XAirUSBRouting(sends: Dictionary(uniqueKeysWithValues: (1...18).map {
            ($0, XAirUSBRouting.Send(source: $0 - 1, tap: tap))
        }))))
        #expect(all.problems.isEmpty)
        #expect(all.cantCheck.isEmpty)
        #expect(all.notes == [.init(kind: .otherTap, usbChannels: Array(1...18), message: "USB 1-18 use the \(name) tap; the standard is AIN.")])
        #expect(all.isFine)
        let one = RoutingCheck.judge(Self.xAirStandard(changing: [3: (2, tap)]))
        #expect(one.notes.map(\.message) == ["USB 3 uses the \(name) tap; the standard is AIN."])
        #expect(one.isFine)
    }

    @Test("X Air: a mix of taps gives one note per tap, in the Mixer's order, beside any problems")
    func xAirMixedTaps() {
        let report = RoutingCheck.judge(Self.xAirStandard(changing: [1: (0, 8), 2: (1, 8), 5: (4, 2), 7: (6, 10), 9: (8, 9), 12: (11, 6)]))
        #expect(report.notes.map(\.message) == [
            "USB 5 uses the IN tap; the standard is AIN.",
            "USB 12 uses the POSTEQ tap; the standard is AIN.",
            "USB 1-2 use the PRE tap; the standard is AIN.",
        ])
        #expect(report.problems.map(\.kind) == [.afterFader, .followsMute])
        #expect(!report.isFine)
    }

    @Test("X Air: POST and the +M taps are still problems, never notes", arguments: [1, 3, 5, 7, 9, 10])
    func xAirMuteAndPostStillFlagged(tap: Int) {
        let report = RoutingCheck.judge(Self.xAirStandard(changing: [5: (4, tap)]))
        #expect(report.notes.isEmpty)
        #expect(report.problems.map(\.kind) == [tap == 10 ? .afterFader : .followsMute])
        #expect(!report.isFine)
    }

    @Test("X Air: the main mix on USB 17-18 at another tap before the main fader is a note against its own standard tap")
    func xAirMainMixOtherTap() {
        let report = RoutingCheck.judge(Self.xAirStandard(lastTwo: .mainMix, changing: [17: (36, 4), 18: (37, 4)]), lastTwo: .mainMix)
        #expect(report.problems.isEmpty)
        #expect(report.notes.map(\.message) == ["USB 17-18 use the PREEQ tap; the standard is PRE."])
        #expect(report.isFine)
    }

    @Test("X32: user outs carrying the right Local In are a note, not a problem")
    func x32UserOutsOnTheRightInput() {
        let routing = X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 29], userOuts: Dictionary(uniqueKeysWithValues: (25...32).map { ($0, $0) }))
        let report = RoutingCheck.judge(.x32(routing), localInputs: 32)
        #expect(report.problems.isEmpty)
        #expect(report.cantCheck.isEmpty)
        #expect(report.notes == [.init(kind: .throughUserOuts, usbChannels: Array(25...32),
                                       message: "USB 25-32 go through user outs 25-32; the standard takes Local In 25-32 directly.")])
        #expect(report.isFine)
        // User outs 1-8 on block 1-8, carrying local inputs 1-8.
        let low = X32CardRouting(cardBlocks: [0: 26, 1: 1, 2: 2, 3: 3], userOuts: [1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 30])
        let lowReport = RoutingCheck.judge(.x32(low), localInputs: 32)
        #expect(lowReport.notes.map(\.message) == ["USB 1-7 go through user outs 1-7; the standard takes Local In 1-7 directly."])
        // A user out on the wrong input still differs.
        #expect(lowReport.problems == [.init(kind: .differs, usbChannels: [8], message: "USB 8 differs from the standard multitrack routing.")])
        let single = X32CardRouting(cardBlocks: [0: 26, 1: 1, 2: 2, 3: 3], userOuts: [1: 1, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7, 7: 8, 8: 9])
        #expect(RoutingCheck.judge(.x32(single), localInputs: 32).notes.map(\.message)
            == ["USB 1 goes through user out 1; the standard takes Local In 1 directly."])
        // On a 16-input model, a user out on Local In 25 records nothing: a problem, not a note.
        let compact = RoutingCheck.judge(.x32(routing), localInputs: 16)
        #expect(compact.notes.isEmpty)
        #expect(compact.problems.map(\.kind) == [.emptySockets])
    }

    @Test("X32: a block of card outputs on another bank than the local inputs differs from the standard")
    func x32Differs() {
        let report = RoutingCheck.judge(.x32(X32CardRouting(cardBlocks: [0: 0, 1: 4, 2: 2, 3: 3])), localInputs: 32)
        #expect(report.problems == [.init(kind: .differs, usbChannels: Array(9...16),
                                          message: "USB 9-16 differ from the standard multitrack routing.")])
    }

    // MARK: X32: can't check yet

    @Test("X32: card outputs carrying Mixer outputs can't be checked for the main mix or the fader yet, and are never fine")
    func x32OutputsCantCheck() {
        let report = RoutingCheck.judge(.x32(X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 20])), localInputs: 32)
        #expect(report.problems.isEmpty)
        #expect(report.cantCheck == [.init(kind: .cantCheckOnX32, usbChannels: Array(25...32),
                                           message: "USB 25-32: can't check on X32 yet whether they carry the main mix or are taken after the fader.")])
        #expect(!report.isFine)
        #expect(report.rows[24].tap == nil)
    }

    @Test("X32: a user out on a Mixer output, or a bank with no known list, can't be checked yet either")
    func x32UserOutAndBankCantCheck() {
        var routing = X32CardRouting(cardBlocks: [0: 24, 1: 1, 2: 2, 3: 29])
        routing.userOuts = Dictionary(uniqueKeysWithValues: (25...32).map { ($0, $0) })
        routing.userOuts[25] = 169  // Out 1
        let report = RoutingCheck.judge(.x32(routing), localInputs: 32)
        #expect(report.cantCheck.map(\.message) == [
            "USB 1-8: can't check on X32 yet whether they carry the main mix or are taken after the fader.",
            "USB 25: can't check on X32 yet whether it carries the main mix or is taken after the fader.",
        ])
        // USB 26-32 carry local inputs 26-32 through user outs: the same signal, by another route than the standard's.
        #expect(report.problems.isEmpty)
        #expect(report.notes.map(\.message) == ["USB 26-32 go through user outs 26-32; the standard takes Local In 26-32 directly."])
        #expect(!report.isFine)
    }

    // MARK: X32 with 16 local inputs

    @Test("X32 with 16 local inputs: the standard routing leaves USB 17-32 on empty sockets, which isn't a fault")
    func x32SixteenInputsStandard() {
        let report = RoutingCheck.judge(.x32(.standard()), localInputs: 16, withSignal: Set(1...16))
        #expect(report.problems.isEmpty)
        #expect(report.cantCheck.isEmpty)
        #expect(report.isFine)
        #expect(report.rows[0...15].allSatisfy { !$0.isEmptySocket && $0.hadSignal == true })
        #expect(report.rows[16...31].allSatisfy { $0.isEmptySocket && $0.hadSignal == false })
    }

    @Test("X32 with 16 local inputs: inputs it doesn't have, moved onto other USB Channels, are a problem")
    func x32SixteenInputsMoved() {
        let report = RoutingCheck.judge(.x32(X32CardRouting(cardBlocks: [0: 2, 1: 1, 2: 2, 3: 3])), localInputs: 16)
        #expect(report.problems == [.init(kind: .emptySockets, usbChannels: Array(1...8),
                                          message: "USB 1-8 carry inputs this Mixer doesn't have, so they record nothing.")])
        #expect(report.rows[0].isEmptySocket)
    }

    @Test("X32 local inputs by model: 32 on the X32 and M32, 16 on the Compact, Producer, Rack and M32R, unknown otherwise",
          arguments: [("X32", 32), ("M32", 32), ("X32C", 16), ("X32P", 16), ("X32RACK", 16), ("x32rack", 16), ("M32R", 16),
                      ("M32C", nil), ("X32CORE", nil), ("XR18", nil), ("", nil)] as [(String, Int?)])
    func x32LocalInputsByModel(model: String, inputs: Int?) {
        #expect(RoutingCheck.x32LocalInputs(model: model) == inputs)
    }

    // MARK: Wording

    @Test("USB Channel lists read as ranges: 1-4 and 9, or 1, 3 and 5-8")
    func usbLists() {
        #expect(RoutingCheck.usbList([3]) == "USB 3")
        #expect(RoutingCheck.usbList([1, 2, 3, 4, 9]) == "USB 1-4 and 9")
        #expect(RoutingCheck.usbList([8, 1, 3, 5, 6, 7]) == "USB 1, 3 and 5-8")
        #expect(RoutingCheck.usbList([17, 18]) == "USB 17-18")
    }

    // MARK: The screen (layer 3)

    @Test("The screen opens with what a multitrack needs, in the glossary's words")
    func explanation() {
        #expect(RoutingCheck.explanation
            == "Each USB Channel becomes one Stem. For a multitrack, each should carry one input from the Mixer, taken before the fader.")
    }

    @Test("A routing read is judged; a Mixer that couldn't be read, or whose routing ShowRecorder can't read, has no report")
    func checkReading() {
        let read = RoutingCheck.check(.routing(.xAir(.standard(lastTwo: .inputs))), withSignal: [1])
        #expect(read?.isFine == true)
        #expect(read?.rows.first?.hadSignal == true)
        #expect(RoutingCheck.check(.unreadable("No reply from 10.0.0.9.")) == nil)
        #expect(RoutingCheck.check(.notOffered) == nil)
    }

    @Test("Without a routing, it says why and shows what each USB Channel carried in the test Take")
    func fallback() {
        #expect(RoutingCheck.fallbackMessage(.notOffered)
            == "ShowRecorder can't read this Mixer's USB routing. Below is what each USB Channel carried in the test Take. The recording guide shows how to set the Mixer up for a multitrack.")
        #expect(RoutingCheck.fallbackMessage(.unreadable("No reply from 10.0.0.9."))
            == "Couldn't read the Mixer's USB routing: No reply from 10.0.0.9. Below is what each USB Channel carried in the test Take. The recording guide shows how to set the Mixer up for a multitrack.")
        #expect(RoutingCheck.fallbackMessage(.routing(.x32(.standard()))) == nil)
        let rows = RoutingCheck.signalRows(usbChannelCount: 3, names: [1: "Kick"], withSignal: [1, 3])
        #expect(rows == [
            .init(usbChannel: 1, label: "USB 1 Kick", hadSignal: true),
            .init(usbChannel: 2, label: "USB 2", hadSignal: false),
            .init(usbChannel: 3, label: "USB 3", hadSignal: true),
        ])
        #expect(RoutingCheck.signalRows(usbChannelCount: 1, names: [:], withSignal: nil) == [.init(usbChannel: 1, label: "USB 1", hadSignal: nil)])
    }

    @Test("The recording guide link is the Mixer's guide on showrecorder.app, or the guides page, tagged as coming from the app")
    func guideLink() {
        #expect(RoutingCheck.guideURL(slug: "xr18").absoluteString
            == "https://showrecorder.app/guides/record/xr18?utm_source=app&utm_campaign=routing-check")
        #expect(RoutingCheck.guideURL(slug: nil).absoluteString
            == "https://showrecorder.app/guides/record?utm_source=app&utm_campaign=routing-check")
    }
}
