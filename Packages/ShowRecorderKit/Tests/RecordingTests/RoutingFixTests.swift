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

    static let foh = MixerIdentity(networkName: "FOH", model: "XR18", firmware: "1.22")

    /// A fake Mixer: what was written, what it answers, and whether a Take is running. It keeps one `MixerConnection` until
    /// it reconnects and, like the Mixer Link, writes nothing on any other.
    @MainActor
    final class FakeMixer {
        var routing: USBSendRouting
        var written: [USBSendRouting] = []
        var recording = false
        private(set) var connection: MixerConnection
        /// What each write leaves as it was, unconfirmed; nil writes and confirms everything.
        var unconfirmed: USBSendRouting?
        var fails = false
        var readFails = false
        /// Runs during each read, as if the Mixer Link or the Mixer changed meanwhile.
        var duringRead: () -> Void = {}
        /// Runs during each write, with the fix, as if the operator pressed Record meanwhile.
        var duringWrite: (RoutingFix) -> Void = { _ in }
        var reads = 0

        init(_ routing: USBSendRouting, _ identity: MixerIdentity = RoutingFixTests.foh) {
            self.routing = routing
            connection = MixerConnection(identity: identity)
        }

        /// The Mixer Link is on a new connection: to the same Mixer, or to another one that answers there now.
        func reconnect(as identity: MixerIdentity? = nil) {
            connection = MixerConnection(identity: identity ?? connection.identity)
        }

        func fix() -> RoutingFix {
            let fix = RoutingFix()
            fix.isRecording = { [unowned self] in self.recording }
            fix.describe = { _ in "No reply from 10.0.0.9." }
            fix.read = { [unowned self] in
                self.reads += 1
                self.duringRead()
                if self.readFails { throw NoReply() }
                return (self.routing, self.connection)
            }
            fix.write = { [unowned self, unowned fix] wanted, connection in
                self.duringWrite(fix)
                if self.fails { throw NoReply() }
                guard connection == self.connection else { return nil }
                self.written.append(wanted)
                self.land(wanted)
                return self.unconfirmed ?? wanted.unconfirmed(in: wanted)
            }
            return fix
        }

        private func land(_ wanted: USBSendRouting) {
            switch (routing, wanted) {
            case (.xAir(var now), .xAir(let wanted)):
                var lost: [Int: XAirUSBRouting.Send] = [:]
                if case .xAir(let left)? = unconfirmed { lost = left.sends }
                for (usb, send) in wanted.sends where lost[usb] == nil { now.sends[usb] = send }
                routing = .xAir(now)
            case (.x32(var now), .x32(let wanted)):
                var lost: [Int: Int] = [:]
                if case .x32(let left)? = unconfirmed { lost = left.cardBlocks }
                for (block, bank) in wanted.cardBlocks where lost[block] == nil { now.cardBlocks[block] = bank }
                now.userOuts.merge(wanted.userOuts) { $1 }
                now.userIns.merge(wanted.userIns) { $1 }
                routing = .x32(now)
            default: break
            }
        }

        /// What the operator confirms: the changes for the routing the check read on this Mixer.
        func confirmed(lastTwo: LastTwoUSBChannels = .inputs) -> RoutingFix.Confirmation {
            RoutingFix.confirmation(for: routing, connection: connection, lastTwo: lastTwo)!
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

    // MARK: The Mixer as it is when writing, not as it was when checked

    static let reconnected = "The Mixer Link reconnected since the check. Nothing was written. Check the Mixer's name and the changes, then try again."

    @Test("A Mixer Link on a new connection since the check writes nothing, even with the same name and routing there, and shows the changes to confirm again")
    func reconnectedSinceTheCheck() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        let confirmed = mixer.confirmed()
        mixer.reconnect()
        await fix.setUp(confirmed, lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == Self.reconnected)
        let again = try #require(fix.reconfirm)
        #expect(again.connection == mixer.connection)
        // The sheet opens again over the message, so it says why itself; one opened from the button doesn't.
        #expect(again.reason == Self.reconnected)
        #expect(mixer.confirmed().reason == nil)
        // Another Mixer can have the same name, so it asks; one opened from the button doesn't.
        #expect(again.question == "Is FOH (XR18) the Mixer to set up?")
        #expect(mixer.confirmed().question == nil)
        await fix.setUp(again, lastTwo: .inputs)
        #expect(mixer.written.count == 1)
    }

    @Test("A Take that holds off the second set up doesn't open the sheet again")
    func takeAfterReconfirm() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        let confirmed = mixer.confirmed()
        mixer.reconnect()
        await fix.setUp(confirmed, lastTwo: .inputs)
        let again = try #require(fix.reconfirm)
        mixer.recording = true
        await fix.setUp(again, lastTwo: .inputs)
        #expect(fix.reconfirm == nil)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
    }

    @Test("The confirm sheet names the Mixer as it named itself on the connection, also after another one answers there")
    func sheetNamesTheConnectionsMixer() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        let confirmed = mixer.confirmed()
        #expect(confirmed.mixer == "FOH (XR18)")
        mixer.reconnect(as: MixerIdentity(networkName: "MON", model: "XR18", firmware: "1.22"))
        await fix.setUp(confirmed, lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(fix.reconfirm?.mixer == "MON (XR18)")
    }

    @Test("A Mixer Link that reconnects right before the write writes nothing, and keeps nothing for Undo")
    func reconnectsBeforeTheWrite() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        mixer.duringWrite = { _ in mixer.reconnect() }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.message == Self.reconnected)
    }

    @Test("A later set up that writes nothing leaves the earlier Undo as it was")
    func refusedLaterSetUpKeepsUndo() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        mixer.duringWrite = { _ in mixer.reconnect() }
        await fix.setUp(mixer.confirmed(lastTwo: .mainMix), lastTwo: .mainMix)
        #expect(mixer.written.count == 1)
        #expect(fix.canUndo)
        // USB 17-18 are still on the inputs written first: Undo knows them.
        mixer.duringWrite = { _ in }
        await fix.undo()
        #expect(fix.undoConfirmation != nil)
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
        #expect(again.reason == fix.message)
        #expect(again.question == nil, "the same connection: nothing to ask about the Mixer")
        #expect(again.lines == ["USB 3: Bus 1 → Ch 3"])
        #expect(again.connection == mixer.connection)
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
        var edited = XAirUSBRouting.standard(lastTwo: .inputs)
        edited.sends[3] = .init(source: 26, tap: 0)
        mixer.routing = .xAir(edited)
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        await fix.undo()
        #expect(mixer.written.last == .xAir(edited))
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
    func confirmSheetUndoNote() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        #expect(fix.undoNote(for: mixer.confirmed()) == "Undo puts the routing back as it is now.")
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.undoNote(for: mixer.confirmed(lastTwo: .mainMix)) == "Undo puts back the routing from before the first set-up.")
        // After a reconnect, only while Undo could still go back to the first one.
        mixer.reconnect()
        #expect(fix.undoNote(for: mixer.confirmed(lastTwo: .mainMix)) == "Undo puts back the routing from before the first set-up.")
        mixer.reconnect(as: MixerIdentity(networkName: "MON", model: "XR18", firmware: "1.22"))
        #expect(fix.undoNote(for: mixer.confirmed(lastTwo: .mainMix)) == "Undo puts the routing back as it is now.")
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

    // MARK: Undo after a reconnect

    /// Set up on FOH, then the Mixer Link reconnects.
    private func setUpThenReconnect(_ mixer: FakeMixer, _ fix: RoutingFix, as identity: MixerIdentity? = nil) async {
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        mixer.reconnect(as: identity)
        mixer.written = []
    }

    @Test("After a reconnect, Undo writes nothing until the operator confirms the changes on the Mixer that answers now")
    func undoAfterReconnectAsks() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        await fix.undo()
        #expect(mixer.written.isEmpty)
        #expect(fix.canUndo)
        let asked = try #require(fix.undoConfirmation)
        #expect(asked.question == "Is FOH (XR18) the Mixer you set up?")
        #expect(asked.confirmation.lines.count == 18)
        #expect(asked.confirmation.lines.first == "USB 1: Ch 1 (AIN) → Main L (POST)")
        #expect(asked.confirmation.connection == mixer.connection)
        await fix.undo(asked)
        #expect(mixer.routing == Self.mainMix)
        #expect(fix.message == "Put back as it was.")
        #expect(!fix.canUndo)
    }

    @Test("Undo on the connection it was made on never asks, and reads nothing first")
    func undoOnTheSameConnection() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        let reads = mixer.reads
        await fix.undo()
        #expect(mixer.reads == reads)
        #expect(fix.undoConfirmation == nil)
        #expect(!fix.canUndo)
    }

    @Test("Undo belongs to the Mixer it was made on: another name, model or firmware writes nothing and says why", arguments: [
        (MixerIdentity(networkName: "MON", model: "XR18", firmware: "1.22"), "MON (XR18), firmware 1.22"),
        (MixerIdentity(networkName: "FOH", model: "XR16", firmware: "1.22"), "FOH (XR16), firmware 1.22"),
        (MixerIdentity(networkName: "FOH", model: "XR18", firmware: "1.26"), "FOH (XR18), firmware 1.26"),
    ])
    func undoOnAnotherMixer(identity: MixerIdentity, named: String) async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix, as: identity)
        await fix.undo()
        #expect(mixer.written.isEmpty)
        #expect(fix.undoConfirmation == nil)
        #expect(fix.canUndo)
        #expect(fix.message == "Nothing was written. The Mixer Link is on \(named). Undo is for FOH (XR18), firmware 1.22. Connect to the Mixer you set up, then tap Undo again.")
    }

    @Test("A partial set up, then a reconnect: every USB Channel is as it was or as written, so Undo works")
    func partialSetUpThenReconnect() async throws {
        let mixer = FakeMixer(Self.mainMix)
        mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [5: .init(source: 4, tap: 0)]))
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        mixer.unconfirmed = nil
        // USB 6 took its source and lost its tap: source and tap are looked at apart.
        guard case .xAir(var half) = mixer.routing else { return }
        half.sends[6] = .init(source: 5, tap: 10)
        mixer.routing = .xAir(half)
        await fix.undo()
        let asked = try #require(fix.undoConfirmation)
        #expect(!asked.confirmation.lines.contains { $0.hasPrefix("USB 5:") })
        #expect(asked.confirmation.lines.contains("USB 6: Ch 6 → Main R"))
        await fix.undo(asked)
        #expect(mixer.routing == Self.mainMix)
        #expect(!fix.canUndo)
    }

    @Test("A partial Undo, then a reconnect: Undo works for the rest")
    func partialUndoThenReconnect() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [5: .init(source: 36, tap: 10)]))
        await fix.undo()
        #expect(fix.canUndo)
        mixer.reconnect()
        mixer.unconfirmed = nil
        await fix.undo()
        let asked = try #require(fix.undoConfirmation)
        #expect(asked.confirmation.lines == ["USB 5: Ch 5 (AIN) → Main L (POST)"])
        await fix.undo(asked)
        #expect(mixer.routing == Self.mainMix)
        #expect(!fix.canUndo)
    }

    static let changed = "changed since the set-up, or this is another Mixer. Check the Mixer Link is on the right Mixer. If it is, change the routing on the Mixer itself."

    @Test("A route changed by hand to something else, then a reconnect: Undo refuses, writes nothing and stays")
    func changedByHandThenReconnect() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        let written = mixer.routing
        guard case .xAir(var edited) = written else { return }
        edited.sends[5] = .init(source: 26, tap: 0)
        mixer.routing = .xAir(edited)
        await fix.undo()
        #expect(fix.message == "Nothing was written. USB 5 was \(Self.changed)")
        // The tap alone counts too.
        edited.sends[6]?.tap = 2
        mixer.routing = .xAir(edited)
        await fix.undo()
        #expect(fix.message == "Nothing was written. USB 5-6 were \(Self.changed)")
        #expect(mixer.written.isEmpty)
        #expect(fix.undoConfirmation == nil)
        #expect(fix.canUndo)
        // Put right on the Mixer, Undo is offered again.
        mixer.routing = written
        await fix.undo()
        #expect(fix.undoConfirmation != nil)
    }

    @Test("After a reconnect to a Mixer that is already as it was, Undo is done and writes nothing")
    func alreadyAsItWas() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        mixer.routing = Self.mainMix
        await fix.undo()
        #expect(mixer.written.isEmpty)
        #expect(!fix.canUndo)
        #expect(fix.undoConfirmation == nil)
        #expect(fix.message == "The routing is already as it was before the set-up. Nothing was written.")
    }

    @Test("Set up A, then B with the same name and another routing: Undo puts back B's own routing")
    func sameNameSecondMixer() async {
        let a = FakeMixer(Self.mainMix)
        let fix = a.fix()
        await fix.setUp(a.confirmed(), lastTwo: .inputs)
        // B answers there now, with its own routing.
        var own = XAirUSBRouting.standard(lastTwo: .inputs)
        own.sends[3] = .init(source: 26, tap: 0)
        a.reconnect()
        a.routing = .xAir(own)
        #expect(fix.undoNote(for: a.confirmed()) == "Undo puts the routing back as it is now.")
        await fix.setUp(a.confirmed(), lastTwo: .inputs)
        await fix.undo()
        #expect(a.routing == .xAir(own))
        #expect(!fix.canUndo)
    }

    @Test("After a reconnect, a set up with the other last-two choice keeps the original routing for Undo")
    func otherLastTwoAfterReconnect() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        await fix.setUp(mixer.confirmed(lastTwo: .mainMix), lastTwo: .mainMix)
        #expect(mixer.written.count == 1)
        // The snapshot keeps its first connection, so Undo asks, and knows what was written last.
        await fix.undo()
        #expect(mixer.written.count == 1)
        await fix.undo(try #require(fix.undoConfirmation))
        #expect(mixer.routing == Self.mainMix)
    }

    @Test("A set up with the other last-two choice that lands only partly, then a reconnect: Undo still knows the first choice and restores the original", arguments: [true, false])
    func partialOtherLastTwoThenReconnect(throwing: Bool) async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        let second = mixer.confirmed(lastTwo: .mainMix)
        // USB 17 takes the second choice; USB 18 stays on the first one.
        if throwing {
            mixer.fails = true
            mixer.duringWrite = { _ in
                guard case .xAir(var half) = mixer.routing else { return }
                half.sends[17] = .init(source: 36, tap: 8)
                mixer.routing = .xAir(half)
            }
        } else {
            mixer.unconfirmed = .xAir(XAirUSBRouting(sends: [18: .init(source: 37, tap: 8)]))
        }
        await fix.setUp(second, lastTwo: .mainMix)
        mixer.fails = false
        mixer.duringWrite = { _ in }
        mixer.unconfirmed = nil
        mixer.reconnect()
        #expect(fix.undoNote(for: mixer.confirmed()) == "Undo puts back the routing from before the first set-up.")
        await fix.undo()
        await fix.undo(try #require(fix.undoConfirmation))
        #expect(mixer.routing == Self.mainMix)
        #expect(!fix.canUndo)
    }

    @Test("A set up that never reaches another Mixer says nothing was written, and leaves the first Mixer's Undo")
    func setUpThatNeverReachesTheWrite() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        let setUpA = mixer.routing
        // B answers there now, and the Mixer Link drops before the write.
        var own = XAirUSBRouting.standard(lastTwo: .inputs)
        own.sends[3] = .init(source: 26, tap: 0)
        mixer.reconnect()
        mixer.routing = .xAir(own)
        let write = fix.write
        fix.write = { _, _ in throw RoutingFix.NotWritten(reason: NoReply()) }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(fix.message == "Couldn't set it up: No reply from 10.0.0.9. Nothing was written.")
        // A is back.
        fix.write = write
        mixer.reconnect()
        mixer.routing = setUpA
        await fix.undo()
        await fix.undo(try #require(fix.undoConfirmation))
        #expect(mixer.routing == Self.mainMix)
    }

    @Test("A connection that is gone when the operator confirms Undo writes nothing, says so, and isn't tried again by itself")
    func staleAtConfirm() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        await fix.undo()
        let asked = try #require(fix.undoConfirmation)
        mixer.reconnect()
        let reads = mixer.reads
        await fix.undo(asked)
        #expect(mixer.written.isEmpty)
        #expect(mixer.reads == reads + 1)
        #expect(fix.undoConfirmation == nil)
        #expect(fix.canUndo)
        #expect(fix.message == "The Mixer Link reconnected. Nothing was written. Tap Undo again.")
    }

    @Test("A routing changed on the Mixer while Undo asked: confirming writes nothing, says so, and keeps Undo")
    func changedWhileUndoAsked() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        await fix.undo()
        let asked = try #require(fix.undoConfirmation)
        guard case .xAir(var edited) = mixer.routing else { return }
        edited.sends[5] = .init(source: 26, tap: 0)
        mixer.routing = .xAir(edited)
        await fix.undo(asked)
        #expect(mixer.written.isEmpty)
        #expect(fix.canUndo)
        #expect(fix.message == "The routing on the Mixer changed. Nothing was written. Tap Undo again.")
    }

    @Test("A Take that started while Undo asked: confirming writes nothing")
    func takeStartedWhileUndoAsked() async throws {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        await fix.undo()
        let asked = try #require(fix.undoConfirmation)
        mixer.recording = true
        await fix.undo(asked)
        #expect(mixer.written.isEmpty)
        #expect(fix.canUndo)
        #expect(fix.message == "Not during a Take. Stop the Take first.")
    }

    @Test("A Mixer that doesn't answer Undo isn't a new connection: nothing is read or asked, and Undo stays")
    func undoThatThrows() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        let reads = mixer.reads
        mixer.fails = true
        await fix.undo()
        #expect(mixer.reads == reads)
        #expect(fix.canUndo)
        #expect(fix.undoConfirmation == nil)
        #expect(fix.message == "Couldn't put it back, and some of it may have been written. No reply from 10.0.0.9. Tap Undo to try again.")
        // Nor does a read that fails after the reconnect change anything.
        mixer.fails = false
        mixer.readFails = true
        await fix.undo()
        #expect(mixer.written.isEmpty)
        #expect(fix.canUndo)
        #expect(fix.message == "Couldn't read the routing before writing: No reply from 10.0.0.9. Nothing was written.")
    }

    @Test("An Undo refused before the write says nothing was written, and stays on the screen with its message")
    func undoThatNeverReachesTheWrite() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        #expect(!fix.hasUndoOrMessage)
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        fix.write = { _, _ in throw RoutingFix.NotWritten(reason: NoReply()) }
        fix.describe = { $0 is NoReply ? "The Mixer Link is down" : "Another error" }
        await fix.undo()
        #expect(fix.message == "Couldn't put it back. Nothing was written. The Mixer Link is down. Tap Undo to try again.")
        #expect(fix.canUndo)
        #expect(fix.hasUndoOrMessage)
    }

    @Test("Opened again, the routing check reads the Mixer again when there is an Undo or a message, but not during a Take or a write")
    func readsAgainWhenOpened() async {
        let mixer = FakeMixer(Self.mainMix)
        let fix = mixer.fix()
        #expect(!fix.readsAgainWhenOpened)
        var whileWriting: Bool?
        mixer.duringWrite = { whileWriting = $0.readsAgainWhenOpened }
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        #expect(whileWriting == false)
        #expect(fix.readsAgainWhenOpened)
        mixer.recording = true
        #expect(!fix.readsAgainWhenOpened)
        mixer.recording = false
        // The Undo is done, its message is still there.
        await fix.undo()
        #expect(!fix.canUndo)
        #expect(fix.readsAgainWhenOpened)
    }

    // MARK: The X32's user outs and ins

    static let x32Users = USBSendRouting.x32(X32CardRouting(
        cardBlocks: [0: 0, 1: 1, 2: 32, 3: 29], userOuts: Dictionary(uniqueKeysWithValues: (25...32).map { ($0, 0) }),
        userIns: Dictionary(uniqueKeysWithValues: (1...8).map { ($0, $0) })))

    @Test("X32 user outs and ins are never written: not by the set up, by Undo, or by Undo after a reconnect", arguments: [false, true])
    func x32UserOutsAndInsNeverWritten(reconnects: Bool) async throws {
        let mixer = FakeMixer(Self.x32Users, MixerIdentity(networkName: "FOH", model: "X32", firmware: "4.06"))
        let fix = mixer.fix()
        await fix.setUp(mixer.confirmed(), lastTwo: .inputs)
        // Someone sets a user out since: Undo leaves it, and it doesn't hold Undo up.
        guard case .x32(var edited) = mixer.routing else { return }
        edited.userOuts[25] = 12
        mixer.routing = .x32(edited)
        if reconnects {
            mixer.reconnect()
            await fix.undo()
            let asked = try #require(fix.undoConfirmation)
            #expect(asked.confirmation.lines == ["USB 17-24: Local In 17-24 → User in 1-8", "USB 25-32: Local In 25-32 → User out 25-32"])
            await fix.undo(asked)
        } else {
            await fix.undo()
        }
        #expect(!fix.canUndo)
        #expect(mixer.written.count == 2)
        for case .x32(let written) in mixer.written {
            #expect(written.userOuts.isEmpty)
            #expect(written.userIns.isEmpty)
        }
        guard case .x32(let now) = mixer.routing else { return }
        #expect(now.cardBlocks == [0: 0, 1: 1, 2: 32, 3: 29])
        #expect(now.userOuts[25] == 12)
    }

    @Test("An X32 card block changed by hand, then a reconnect: Undo refuses and names its USB Channels")
    func x32BlockChangedByHand() async {
        let mixer = FakeMixer(Self.x32Users, MixerIdentity(networkName: "FOH", model: "X32", firmware: "4.06"))
        let fix = mixer.fix()
        await setUpThenReconnect(mixer, fix)
        guard case .x32(var edited) = mixer.routing else { return }
        edited.cardBlocks[3] = 20
        mixer.routing = .x32(edited)
        await fix.undo()
        #expect(mixer.written.isEmpty)
        #expect(fix.canUndo)
        #expect(fix.message == "Nothing was written. USB 25-32 were \(Self.changed)")
    }
}
