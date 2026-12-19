import MixerLink
@testable import Recording
import Testing

/// "Set it up for recording" (#1400): shows the changes first, writes the standard routing over the Mixer Link only
/// after the operator confirms, says which USB Channels the Mixer didn't read back, and Undo puts the earlier routing
/// back. Never during a Take. Against a fake Mixer: closures stand in for `USBRoutingControl`.
@MainActor
@Suite("Routing fix")
struct RoutingFixTests {
    struct NoReply: Error {}

    /// A fake Mixer: what was written, what it answers, and whether a Take is running.
    @MainActor
    final class FakeMixer {
        var routing: USBSendRouting
        var written: [USBSendRouting] = []
        var recording = false
        var name: String? = "FOH · XR18"
        /// What each write leaves unconfirmed; nil confirms everything.
        var unconfirmed: USBSendRouting?
        var fails = false

        init(_ routing: USBSendRouting) { self.routing = routing }

        func fix() -> RoutingFix {
            let fix = RoutingFix()
            fix.isRecording = { [unowned self] in self.recording }
            fix.mixerName = { [unowned self] in self.name }
            fix.describe = { _ in "No reply from 10.0.0.9." }
            fix.write = { [unowned self] wanted in
                if self.fails { throw NoReply() }
                self.written.append(wanted)
                return self.unconfirmed ?? wanted.unconfirmed(in: wanted)
            }
            return fix
        }
    }

    static let mainMix = USBSendRouting.xAir(XAirUSBRouting(sends: Dictionary(uniqueKeysWithValues: (1...18).map {
        ($0, XAirUSBRouting.Send(source: $0 % 2 == 1 ? 36 : 37, tap: 10))
    })))

    // MARK: The changes, shown first

    @Test("The changes are the standard routing's differences, one plain line per USB Channel on the X Air")
    func xAirChanges() throws {
        var routing = XAirUSBRouting.standard(lastTwo: .inputs)
        routing.sends[3] = .init(source: 26, tap: 0)
        routing.sends[5] = .init(source: 4, tap: 10)
        let current = USBSendRouting.xAir(routing)
        let changes = try #require(RoutingFix.changes(to: current, lastTwo: .inputs))
        #expect(changes == .xAir(XAirUSBRouting(sends: [3: .init(source: 2, tap: 0), 5: .init(source: 4, tap: 0)])))
        #expect(RoutingFix.changeLines(changes, from: current) == ["USB 3: Bus 1 → Ch 3", "USB 5: Ch 5 (POST) → Ch 5 (AIN)"])
    }

    @Test("Every USB Channel on the main mix changes to its input, with the last two as chosen")
    func xAirMainMixChanges() throws {
        let inputs = try #require(RoutingFix.changes(to: Self.mainMix, lastTwo: .inputs))
        let lines = RoutingFix.changeLines(inputs, from: Self.mainMix)
        #expect(lines.count == 18)
        #expect(lines.first == "USB 1: Main L (POST) → Ch 1 (AIN)")
        #expect(lines.last == "USB 18: Main R (POST) → Aux in R (AIN)")
        let mainMix = try #require(RoutingFix.changes(to: Self.mainMix, lastTwo: .mainMix))
        #expect(RoutingFix.changeLines(mainMix, from: Self.mainMix).last == "USB 18: Main R (POST) → Main R (PRE)")
    }

    @Test("On the X32 a block of eight changes as one line, always to the inputs")
    func x32Changes() throws {
        let current = USBSendRouting.x32(X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 29],
                                                        userOuts: Dictionary(uniqueKeysWithValues: (25...32).map { ($0, 0) })))
        let changes = try #require(RoutingFix.changes(to: current, lastTwo: .mainMix))
        #expect(changes == .x32(X32CardRouting(cardBlocks: [3: 3])))
        #expect(RoutingFix.changeLines(changes, from: current) == ["USB 25-32: Nothing → Local In 25-32"])
        let outputs = USBSendRouting.x32(X32CardRouting(cardBlocks: [0: 20, 1: 1, 2: 2, 3: 3]))
        #expect(RoutingFix.changeLines(try #require(RoutingFix.changes(to: outputs, lastTwo: .inputs)), from: outputs)
            == ["USB 1-8: Output 1-8 → Local In 1-8"])
    }

    @Test("A routing that is already the standard has nothing to change, so nothing is offered")
    func nothingToChange() {
        #expect(RoutingFix.changes(to: .xAir(.standard(lastTwo: .inputs)), lastTwo: .inputs) == nil)
        #expect(RoutingFix.changes(to: .x32(.standard()), lastTwo: .inputs) == nil)
        #expect(!RoutingFix.offersSetUp(changes: nil, isRecording: false))
        #expect(RoutingFix.offersSetUp(changes: RoutingFix.changes(to: Self.mainMix, lastTwo: .inputs), isRecording: false))
        #expect(!RoutingFix.offersSetUp(changes: RoutingFix.changes(to: Self.mainMix, lastTwo: .inputs), isRecording: true))
    }

    // MARK: Writing, after the operator confirms

    @Test("Confirmed, it writes only the changes, keeps the routing as it was for Undo, and says the Mixer read them back")
    func confirmFlow() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        #expect(!fix.canUndo)
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        #expect(mixer.written == [RoutingFix.changes(to: Self.mainMix, lastTwo: .inputs)!])
        #expect(fix.unconfirmed.isEmpty)
        #expect(fix.message == "Set up for recording. The Mixer read back every change.")
        #expect(fix.canUndo)
    }

    @Test("USB Channels the Mixer didn't read back as written are named, so the operator checks them")
    func unconfirmedReadBack() async {
        let mixer = FakeMixer(Self.mainMix)
        mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [5: .init(source: 4, tap: 0), 6: .init(source: 5, tap: 0), 9: .init(source: 8, tap: 0)]))
        let fix = mixer.fix()
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        #expect(fix.unconfirmed == [5, 6, 9])
        #expect(fix.message == "Couldn't confirm USB 5-6 and 9: the Mixer didn't read them back as written. Check them on the Mixer, or try again.")
        #expect(fix.canUndo)
    }

    @Test("X32 blocks that didn't read back are named by the USB Channels they carry")
    func x32Unconfirmed() async {
        let current = USBSendRouting.x32(X32CardRouting(cardBlocks: [0: 0, 1: 1, 2: 2, 3: 20]))
        let mixer = FakeMixer(current)
        mixer.unconfirmed = .x32(X32CardRouting(cardBlocks: [3: 3]))
        let fix = mixer.fix()
        await fix.setUp(from: current, lastTwo: .inputs)
        #expect(fix.unconfirmed == Array(25...32))
    }

    @Test("Undo writes the whole routing as it was before, and is then done")
    func undo() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        await fix.undo()
        #expect(mixer.written.last == Self.mainMix)
        #expect(fix.message == "Put back as it was.")
        #expect(!fix.canUndo)
    }

    @Test("A write that fails says why, and keeps the routing as it was, so Undo can still put it back")
    func failedWrite() async {
        let mixer = FakeMixer(Self.mainMix)
        mixer.fails = true
        let fix = mixer.fix()
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        #expect(fix.message == "Couldn't set it up: No reply from 10.0.0.9. Undo puts back what was there.")
        #expect(fix.canUndo)
        mixer.fails = false
        await fix.undo()
        #expect(mixer.written == [Self.mainMix])
        #expect(!fix.canUndo)
    }

    // MARK: Never during a Take

    @Test("During a Take it is refused, writing nothing: set up and Undo both, even with the sheet already open")
    func refusedDuringTake() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.recording = true
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
        #expect(!fix.canUndo)
        mixer.recording = false
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        mixer.recording = true
        await fix.undo()
        #expect(mixer.written.count == 1)
        #expect(fix.canUndo)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
    }

    @Test("Undo belongs to the Mixer it was made on: on another Mixer it writes nothing and says why")
    func undoOnAnotherMixer() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(from: Self.mainMix, lastTwo: .inputs)
        mixer.name = "MON · XR18"
        await fix.undo()
        #expect(mixer.written.count == 1)
        #expect(fix.message == "Undo puts back the routing of FOH · XR18, and the Mixer Link is on another Mixer now.")
    }
}
