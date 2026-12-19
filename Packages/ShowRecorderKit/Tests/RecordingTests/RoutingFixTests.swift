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
        var readFails = false
        /// Runs during each read, as if the Mixer Link or the Mixer changed meanwhile.
        var duringRead: () -> Void = {}
        /// Runs during each write, with the fix, as if the operator pressed Record meanwhile.
        var duringWrite: (RoutingFix) -> Void = { _ in }
        var reads = 0

        init(_ routing: USBSendRouting) { self.routing = routing }

        func fix() -> RoutingFix {
            let fix = RoutingFix()
            fix.isRecording = { [unowned self] in self.recording }
            fix.mixerName = { [unowned self] in self.name }
            fix.describe = { _ in "No reply from 10.0.0.9." }
            fix.read = { [unowned self] in
                self.reads += 1
                self.duringRead()
                if self.readFails { throw NoReply() }
                return self.routing
            }
            fix.write = { [unowned self, unowned fix] wanted in
                self.duringWrite(fix)
                if self.fails { throw NoReply() }
                self.written.append(wanted)
                return self.unconfirmed ?? wanted.unconfirmed(in: wanted)
            }
            return fix
        }

        /// What the operator confirms: the changes for the routing the check read on this Mixer.
        func confirmed(lastTwo: LastTwoUSBChannels = .inputs) -> RoutingFix.Confirmation {
            RoutingFix.confirmation(for: routing, mixer: name, lastTwo: lastTwo)!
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.unconfirmed == Array(25...32))
    }

    @Test("Undo writes the whole routing as it was before, and is then done")
    func undo() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(mixer.reads == 0)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
        #expect(!fix.canUndo)
        mixer.recording = false
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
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
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        mixer.name = "MON · XR18"
        await fix.undo()
        #expect(mixer.written.count == 1)
        #expect(fix.message == "Undo puts back the routing of FOH · XR18, and the Mixer Link is on another Mixer now.")
    }

    // MARK: The Mixer as it is when writing, not as it was when checked

    @Test("A Mixer Link that moved to another Mixer since the check writes nothing there, and says so")
    func linkMovedSinceTheCheck() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        let confirmed = mixer.confirmed()
        mixer.name = "MON · XR18"
        await fix.setUp(confirmed, lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == "The check read FOH · XR18, and the Mixer Link is on another Mixer now. Nothing was written: run the check again.")
    }

    @Test("A Mixer Link that moves while the routing is read again writes nothing, and keeps nothing for Undo")
    func linkMovesDuringTheRead() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.duringRead = { mixer.name = "MON · XR18" }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == "The check read FOH · XR18, and the Mixer Link is on another Mixer now. Nothing was written: run the check again.")
        // Undo after a move writes nothing either.
        mixer.duringRead = {}
        mixer.name = "FOH · XR18"
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        mixer.name = "MON · XR18"
        await fix.undo()
        #expect(mixer.written.count == 1)
    }

    @Test("A routing changed on the Mixer since the check writes nothing and shows the changes as they are now; Undo then puts back that read")
    func routingChangedSinceTheCheck() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        let confirmed = mixer.confirmed()
        var edited = XAirUSBRouting.standard(lastTwo: .inputs)
        edited.sends[3] = .init(source: 26, tap: 0)
        mixer.routing = .xAir(edited)
        await fix.setUp(confirmed, lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == "The routing on the Mixer changed since the check. Nothing was written: confirm the changes as they are now.")
        let again = try #require(fix.reconfirm)
        #expect(again.lines == ["USB 3: Bus 1 → Ch 3"])
        #expect(again.mixer == "FOH · XR18")
        await fix.setUp(again, lastTwo: .inputs)
        #expect(mixer.written == [.xAir(XAirUSBRouting(sends: [3: .init(source: 2, tap: 0)]))])
        #expect(fix.reconfirm == nil)
        // Undo puts back the routing read right before the write, not the main mix the check read first.
        await fix.undo()
        #expect(mixer.written.last == .xAir(edited))
    }

    @Test("A read before the write that fails writes nothing, and says why")
    func freshReadFails() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.readFails = true
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == "Couldn't read the routing before writing: No reply from 10.0.0.9. Nothing was written.")
    }

    // MARK: No Take while writing

    @Test("While it reads and writes, a Take can't start, and says why")
    func takeRefusedWhileWriting() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        #expect(fix.refusesTakeStart == nil)
        var duringRead: String?, duringWrite: String?
        mixer.duringRead = { duringRead = fix.refusesTakeStart }
        mixer.duringWrite = { duringWrite = $0.refusesTakeStart }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(duringRead == "Setting up the Mixer's USB routing. Try again in a moment.")
        #expect(duringWrite == "Setting up the Mixer's USB routing. Try again in a moment.")
        #expect(fix.refusesTakeStart == nil)
        var duringUndo: String?
        mixer.duringWrite = { duringUndo = $0.refusesTakeStart }
        await fix.undo()
        #expect(duringUndo == "Setting up the Mixer's USB routing. Try again in a moment.")
    }

    @Test("A Take starting, or asked for, counts as a Take: nothing is written then")
    func startStatesCount() {
        #expect(!RoutingFix.takeUnderWay(isRecording: false, isStarting: false, startRequested: false))
        #expect(RoutingFix.takeUnderWay(isRecording: true, isStarting: false, startRequested: false))
        #expect(RoutingFix.takeUnderWay(isRecording: false, isStarting: true, startRequested: false))
        #expect(RoutingFix.takeUnderWay(isRecording: false, isStarting: false, startRequested: true))
    }

    @Test("A Take that started during the write is never told the set up worked")
    func takeStartedDuringWrite() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.duringWrite = { _ in mixer.recording = true }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.message == "A Take started while the routing was being written. Check that Take's Stems: some USB Channels may have changed partway through.")
        mixer.recording = false
        mixer.duringWrite = { _ in mixer.recording = true }
        await fix.undo()
        #expect(fix.message == "A Take started while the routing was being written. Check that Take's Stems: some USB Channels may have changed partway through.")
        #expect(fix.canUndo)
    }

    @Test("A retry after an unconfirmed write keeps the routing from before the first set up, so Undo puts that back")
    func retryKeepsTheFirstSnapshot() async {
        let mixer = FakeMixer(Self.mainMix)
        mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [5: .init(source: 4, tap: 0)]))
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        // The Mixer now has every change but USB 5.
        var half = XAirUSBRouting.standard(lastTwo: .inputs)
        half.sends[5] = .init(source: 36, tap: 10)
        mixer.routing = .xAir(half)
        mixer.unconfirmed = nil
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        await fix.undo()
        #expect(mixer.written.last == Self.mainMix)
        #expect(!fix.canUndo)
    }

    @Test("A second set up after changing the last two USB Channels keeps the first snapshot, so Undo puts back the original")
    func lastTwoChangeKeepsTheFirstSnapshot() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(lastTwo: .inputs), lastTwo: .inputs)
        mixer.routing = .xAir(.standard(lastTwo: .inputs))
        await fix.setUp(mixer.confirmed(lastTwo: .mainMix), lastTwo: .mainMix)
        #expect(mixer.written.count == 2)
        await fix.undo()
        #expect(mixer.written.last == Self.mainMix)
        #expect(!fix.canUndo)
        // After a successful Undo, the next set up takes a new snapshot.
        mixer.routing = Self.mainMix
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.undoRouting == Self.mainMix)
    }

    @Test("A Take that started during a write with unconfirmed USB Channels hears of both")
    func takeStartedAndUnconfirmed() async {
        let mixer = FakeMixer(Self.mainMix)
        mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [9: .init(source: 8, tap: 0)]))
        let fix = mixer.fix()
        mixer.duringWrite = { _ in mixer.recording = true }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.message == "A Take started while the routing was being written. Check that Take's Stems: some USB Channels may have changed partway through. Couldn't confirm USB 9: the Mixer didn't read it back as written. Check it on the Mixer, or try again.")
    }

    @Test("The confirm sheet says what Undo will put back: the routing as it is now, or the one from before the first set up")
    func confirmSheetUndoNote() {
        #expect(RoutingFix.undoNote(canUndo: false) == "Undo puts the routing back as it is now.")
        #expect(RoutingFix.undoNote(canUndo: true) == "Undo puts back the routing from before the first set-up.")
    }

    @Test("A Take that started during the read writes nothing")
    func takeStartedDuringRead() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.duringRead = { mixer.recording = true }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
    }
}
