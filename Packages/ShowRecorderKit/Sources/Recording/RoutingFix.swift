import Foundation
import MixerLink
import Observation

/// "Set it up for recording" (#1400): writes the standard routing over the Mixer Link, after showing the changes and
/// only once the operator confirms, and Undo puts the routing as it was back. Never during a Take: the recording would
/// change mid-Take.
///
/// The record screen keeps it, so closing the routing check loses nothing and Undo is still there when it opens again.
/// What is written is held to what the operator confirmed: right before writing, the routing is read again, and a new
/// Mixer connection or a routing changed since the check writes nothing. Every write names the connection its routing was
/// read on, and the Mixer Link refuses it on any other. Undo puts back that fresh read: on its own connection at once,
/// after a reconnect only when the Mixer matches (`undoRefusal`) and the operator confirms again. While it reads and
/// writes, no Take can start (`refusesTakeStart`). The Mixer is reached through closures (the app gives them
/// `USBRoutingControl`), so this tests without a network.
@MainActor
@Observable
public final class RoutingFix {
    /// What the last set up or Undo did, in plain words; nil before either.
    public private(set) var message: String?
    /// The USB Channels the Mixer didn't read back as written, last time.
    public private(set) var unconfirmed: [Int] = []
    /// A write is under way.
    public private(set) var isWriting = false
    /// What Undo puts back, and where; nil when there is nothing to undo.
    private(set) var snapshot: Snapshot?
    /// The changes as they are now, when the routing or the Mixer connection changed since the check: shown to confirm again.
    public private(set) var reconfirm: Confirmation?
    /// Undo's changes on a new Mixer connection: shown to confirm before anything is written.
    public private(set) var undoConfirmation: UndoConfirmation?

    /// Whether a Take is running, starting or asked for (`takeUnderWay`), read before and after every read and write.
    @ObservationIgnored public var isRecording: () -> Bool = { false }
    /// Reads the linked Mixer's routing and the connection it is on (`USBRoutingControl.readUSBRouting`), right before writing.
    @ObservationIgnored public var read: () async throws -> (routing: USBSendRouting, connection: MixerConnection) = { throw NoMixer() }
    /// Writes a routing on that connection and returns what of it didn't read back; nil when the connection is no longer
    /// the Mixer's, and nothing was written (`USBRoutingControl.setUSBRouting`).
    @ObservationIgnored public var write: (USBSendRouting, MixerConnection) async throws -> USBSendRouting? = { _, _ in throw NoMixer() }
    /// A failed write's reason, in the app's words (`MixerLinkWording`).
    @ObservationIgnored public var describe: (any Error) -> String = { _ in "The Mixer didn't answer." }

    struct NoMixer: Error {}

    /// What `write` throws when it knows nothing was sent, and why: any other error may have come partway.
    public struct NotWritten: Error {
        public let reason: any Error

        public init(reason: any Error) { self.reason = reason }
    }

    public init() {}

    public var canUndo: Bool { snapshot != nil }
    /// Whether the screen has an Undo or a message to show, also while the Mixer's routing can't be read.
    public var hasUndoOrMessage: Bool { canUndo || message != nil }
    /// Whether the screen, opened again, reads the Mixer again: a set up or an Undo may have changed the routing since the
    /// Soundcheck read it. Not during a Take or a write.
    public var readsAgainWhenOpened: Bool { hasUndoOrMessage && !isWriting && !isRecording() }

    /// What Undo needs, saved as one: the routing before the first set up, the connection it was read on, never replaced on
    /// its own, and every whole standard routing written over it since: a write that landed only partly leaves some of each.
    struct Snapshot: Equatable {
        let original: USBSendRouting
        let connection: MixerConnection
        var standards: [USBSendRouting]

        /// What Undo writes: on the X32 only the card blocks, as the set up does. The user outs and ins may have changed
        /// since, and nobody would see them overwritten.
        var putBack: USBSendRouting {
            guard case .x32(let routing) = original else { return original }
            return .x32(X32CardRouting(cardBlocks: routing.cardBlocks))
        }
    }

    /// What the operator confirms: the changes for the routing the check read, and the connection it read them on.
    public struct Confirmation: Equatable, Identifiable, Sendable {
        /// The routing as the check read it.
        public let current: USBSendRouting
        public let changes: USBSendRouting
        /// The Mixer connection the routing was read on.
        public let connection: MixerConnection
        /// Why nothing was written, on a sheet that opens again (`reconfirm`): it covers the message behind it.
        public let reason: String?

        public init(current: USBSendRouting, changes: USBSendRouting, connection: MixerConnection, reason: String? = nil) {
            self.current = current
            self.changes = changes
            self.connection = connection
            self.reason = reason
        }

        /// The Mixer, as it named itself on that connection: "FOH (XR18)".
        public var mixer: String { connection.identity.nameAndModel }
        /// What a sheet that opens again after a reconnect asks first: another Mixer can have the same name.
        public var question: String? { reason == RoutingFix.reconnectedSinceCheck ? "Is \(mixer) the Mixer to set up?" : nil }
        /// The changes in plain words, as the confirm sheet shows them.
        public var lines: [String] { RoutingFix.changeLines(changes, from: current) }
        public var id: String { lines.joined(separator: "\n") }
    }

    /// What the operator confirms when Undo goes to a new Mixer connection.
    public struct UndoConfirmation: Equatable, Identifiable, Sendable {
        public let confirmation: Confirmation

        public var question: String { "Is \(confirmation.mixer) the Mixer you set up?" }
        public static let explanation = "The Mixer Link reconnected since the set-up, and another Mixer can have the same name. If you're not sure, tap Cancel. Nothing is written until you tap Put Back."
        public var id: String { confirmation.id }
    }

    /// The confirmation for a routing read on `connection`; nil when there is nothing to change.
    nonisolated public static func confirmation(for current: USBSendRouting, connection: MixerConnection, lastTwo: LastTwoUSBChannels) -> Confirmation? {
        changes(to: current, lastTwo: lastTwo).map { Confirmation(current: current, changes: $0, connection: connection) }
    }

    /// A Take running, starting, or asked for and not yet starting: all of them hold off a write.
    nonisolated public static func takeUnderWay(isRecording: Bool, isStarting: Bool, startRequested: Bool) -> Bool {
        isRecording || isStarting || startRequested
    }

    /// Why a Take can't start now: the routing is being read or written. Nil when it can.
    public var refusesTakeStart: String? { isWriting ? Self.busy : nil }

    /// The confirm sheet's note on Undo: when setting up keeps the earlier snapshot, Undo puts back that one, not the
    /// routing now.
    public func undoNote(for confirmed: Confirmation) -> String {
        keepsSnapshot(for: confirmed.current, on: confirmed.connection)
            ? "Undo puts back the routing from before the first set-up." : "Undo puts the routing back as it is now."
    }

    /// Whether setting up `fresh`, read on `connection`, keeps the snapshot: on the same connection, or on a new one where
    /// Undo could still use it. Otherwise it belongs to another Mixer, and the set up takes a new one.
    private func keepsSnapshot(for fresh: USBSendRouting, on connection: MixerConnection) -> Bool {
        guard let snapshot else { return false }
        return snapshot.connection == connection || Self.undoRefusal(of: snapshot, for: fresh, on: connection) == nil
    }

    /// Why Undo can't put `snapshot` back on a new connection, where `fresh` was read; nil when it can. The Mixer must answer
    /// with the same name, model and firmware, and every USB Channel must be as it was or as ShowRecorder wrote it.
    nonisolated static func undoRefusal(of snapshot: Snapshot, for fresh: USBSendRouting, on connection: MixerConnection) -> String? {
        let now = connection.identity, setUp = snapshot.connection.identity
        guard now == setUp else {
            return "Nothing was written. The Mixer Link is on \(describe(now)). Undo is for \(describe(setUp)). Connect to the Mixer you set up, then tap Undo again."
        }
        let others = usbChannelsNotSetUp(in: fresh, since: snapshot)
        guard others.isEmpty else {
            return "Nothing was written. \(RoutingCheck.usbList(others)) \(others.count == 1 ? "was" : "were") changed since the set-up, or this is another Mixer. Check the Mixer Link is on the right Mixer. If it is, change the routing on the Mixer itself."
        }
        return nil
    }

    /// "FOH (XR18), firmware 1.22".
    nonisolated private static func describe(_ identity: MixerIdentity) -> String {
        "\(identity.nameAndModel), firmware \(identity.firmware)"
    }

    /// The USB Channels in `fresh` that are neither as `snapshot` read them nor as ShowRecorder wrote them. On the X Air the
    /// source and the tap count apart, since one of the two writes can be lost; on the X32 only the card blocks count.
    nonisolated private static func usbChannelsNotSetUp(in fresh: USBSendRouting, since snapshot: Snapshot) -> [Int] {
        // A routing of another family holds nothing `fresh` could match, so all of it counts as changed.
        let known = [snapshot.original] + snapshot.standards
        switch fresh {
        case .xAir(let now):
            return (1...XAirUSBRouting.usbChannelCount).filter { usb in
                guard let send = now.sends[usb] else { return true }
                let sends = known.compactMap { if case .xAir(let routing) = $0 { routing.sends[usb] } else { nil } }
                return !sends.contains { $0.source == send.source } || !sends.contains { $0.tap == send.tap }
            }
        case .x32(let now):
            return (0...3).filter { block in
                guard let bank = now.cardBlocks[block] else { return true }
                return !known.contains { if case .x32(let routing) = $0 { routing.cardBlocks[block] == bank } else { false } }
            }.flatMap(usbChannels(ofBlock:))
        }
    }

    nonisolated public static let busy = "Setting up the Mixer's USB routing. Try again in a moment."
    nonisolated static let takeRunning = "Not during a Take. Stop the Take first."
    nonisolated static let takeStartedDuringWrite = "A Take started while the routing was being written. Check that Take's Stems: some USB Channels may have changed partway through."
    /// A Take started during the write, with what the Mixer didn't read back, if anything.
    nonisolated static func takeStartedDuringWrite(unconfirmed: [Int]) -> String {
        unconfirmed.isEmpty ? takeStartedDuringWrite : "\(takeStartedDuringWrite) \(unconfirmedMessage(unconfirmed))"
    }
    nonisolated static let changedSinceCheck = "The routing on the Mixer changed since the check. Nothing was written: confirm the changes as they are now."
    nonisolated static let reconnectedSinceCheck = "The Mixer Link reconnected since the check. Nothing was written. Check the Mixer's name and the changes, then try again."
    nonisolated static let reconnectedDuringUndo = "The Mixer Link reconnected. Nothing was written. Tap Undo again."
    nonisolated static let changedDuringUndo = "The routing on the Mixer changed. Nothing was written. Tap Undo again."
    nonisolated static let alreadyPutBack = "The routing is already as it was before the set-up. Nothing was written."

    /// The writes that make `current` the standard routing, with `lastTwo` on the X Air (the X32 offers only the inputs
    /// there, #1406); nil when there is nothing to change.
    nonisolated public static func changes(to current: USBSendRouting, lastTwo: LastTwoUSBChannels) -> USBSendRouting? {
        guard let changes = standard(for: current, lastTwo: lastTwo).changes(from: current), !changes.isEmpty else { return nil }
        return changes
    }

    /// The whole standard routing for `current`'s family.
    nonisolated private static func standard(for current: USBSendRouting, lastTwo: LastTwoUSBChannels) -> USBSendRouting {
        switch current {
        case .xAir: .xAir(.standard(lastTwo: lastTwo))
        case .x32: .x32(.standard())
        }
    }

    /// Whether to offer "Set it up for recording": something to change, and no Take running.
    nonisolated public static func offersSetUp(changes: USBSendRouting?, isRecording: Bool) -> Bool {
        changes != nil && !isRecording
    }

    /// The changes in plain words, shown before anything is written: "USB 3: Bus 1 → Ch 3", "USB 5: Ch 5 (POST) → Ch 5
    /// (AIN)" (the tap as X AIR Edit names it, only when it changes), "USB 25-32: Nothing → Local In 25-32" (an X32 block).
    nonisolated public static func changeLines(_ changes: USBSendRouting, from current: USBSendRouting) -> [String] {
        let before = Dictionary(uniqueKeysWithValues: current.channels.map { ($0.usbChannel, $0) })
        switch (changes, current) {
        case (.xAir(let wanted), .xAir(let read)):
            return wanted.sends.keys.sorted().compactMap { usb in
                guard let send = wanted.sends[usb] else { return nil }
                let to = RoutingCheck.describe(XAirUSBRouting.source(ofNumber: send.source), isXAir: true)
                guard let old = read.sends[usb] else { return "USB \(usb): \(to)" }
                let from = RoutingCheck.describe(XAirUSBRouting.source(ofNumber: old.source), isXAir: true)
                if old.tap == send.tap { return "USB \(usb): \(from) → \(to)" }
                return "USB \(usb): \(from) (\(tapName(old.tap))) → \(to) (\(tapName(send.tap)))"
            }
        case (.x32(let wanted), .x32):
            let after = Dictionary(uniqueKeysWithValues: wanted.channels.map { ($0.usbChannel, $0) })
            return wanted.cardBlocks.keys.sorted().map { block in
                let usbs = usbChannels(ofBlock: block)
                let from = span(usbs.compactMap { before[$0].map { RoutingCheck.describe($0.source, isXAir: false) } })
                let to = span(usbs.compactMap { after[$0].map { RoutingCheck.describe($0.source, isXAir: false) } })
                return "\(RoutingCheck.usbList(usbs)): \(from) → \(to)"
            }
        default:
            return []
        }
    }

    /// The X Air's tap names, as X AIR Edit shows them.
    nonisolated static func tapName(_ tap: Int) -> String {
        let names = ["AIN", "AIN+M", "IN", "IN+M", "PREEQ", "PREEQ+M", "POSTEQ", "POSTEQ+M", "PRE", "PRE+M", "POST"]
        return names.indices.contains(tap) ? names[tap] : "tap \(tap)"
    }

    /// Eight sources as one: "Nothing", "Local In 25-32", or the first and last.
    nonisolated static func span(_ names: [String]) -> String {
        guard let first = names.first, let last = names.last else { return "" }
        if names.allSatisfy({ $0 == first }) { return first }
        func split(_ name: String) -> (String, Int)? {
            guard let space = name.lastIndex(of: " "), let number = Int(name[name.index(after: space)...]) else { return nil }
            return (String(name[..<space]), number)
        }
        let parts = names.compactMap(split)
        if parts.count == names.count, let start = parts.first, parts.allSatisfy({ $0.0 == start.0 }),
           parts.enumerated().allSatisfy({ $0.element.1 == start.1 + $0.offset }) {
            return "\(start.0) \(start.1)-\(start.1 + parts.count - 1)"
        }
        return "\(first) to \(last)"
    }

    /// The USB Channels a routing's writes land on: the X Air's sends, the X32's card blocks.
    nonisolated static func usbChannels(of routing: USBSendRouting) -> [Int] {
        switch routing {
        case .xAir(let left): left.sends.keys.sorted()
        case .x32(let left): left.cardBlocks.keys.sorted().flatMap(usbChannels(ofBlock:))
        }
    }

    /// The eight USB Channels of an X32 card block: 25-32 for block 3.
    nonisolated private static func usbChannels(ofBlock block: Int) -> [Int] { Array((block * 8 + 1)...(block * 8 + 8)) }

    nonisolated static func unconfirmedMessage(_ usbs: [Int]) -> String {
        "Couldn't confirm \(RoutingCheck.usbList(usbs)): the Mixer didn't read \(usbs.count == 1 ? "it" : "them") back as written. Check \(usbs.count == 1 ? "it" : "them") on the Mixer, or try again."
    }

    /// Writes the changes the operator confirmed, after reading the routing again: a new Mixer connection, or a routing
    /// changed since the check, writes nothing, and the changes are offered again, as `reconfirm`. The fresh read is kept
    /// for Undo, the first time on this Mixer (until an Undo succeeds), even when the write fails. Refused during a Take, and
    /// never reports success when one started meanwhile.
    public func setUp(_ confirmed: Confirmation, lastTwo: LastTwoUSBChannels) async {
        guard !isWriting else { return }
        reconfirm = nil
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        isWriting = true
        defer { isWriting = false }
        guard let (fresh, connection) = await readAgain() else { return }
        guard let changes = Self.changes(to: fresh, lastTwo: lastTwo) else {
            message = "Already set up for recording."
            return
        }
        guard connection == confirmed.connection, fresh == confirmed.current, changes == confirmed.changes else {
            let reason = connection == confirmed.connection ? Self.changedSinceCheck : Self.reconnectedSinceCheck
            reconfirm = Confirmation(current: fresh, changes: changes, connection: connection, reason: reason)
            message = reason
            return
        }
        // The earliest snapshot on this Mixer stays: a retry after "Couldn't confirm", or a second set up after another
        // last-two choice, would otherwise keep a half-written or already set-up routing for Undo.
        let earlier = snapshot
        let standard = Self.standard(for: fresh, lastTwo: lastTwo)
        if keepsSnapshot(for: fresh, on: connection) {
            snapshot?.standards.append(standard)
        } else {
            snapshot = Snapshot(original: fresh, connection: connection, standards: [standard])
        }
        do {
            guard let left = try await write(changes, connection) else {
                // Nothing was written, so Undo is as it was before this set up.
                snapshot = earlier
                unconfirmed = []
                message = Self.reconnectedSinceCheck
                return
            }
            unconfirmed = Self.usbChannels(of: left)
            if isRecording() {
                message = Self.takeStartedDuringWrite(unconfirmed: unconfirmed)
            } else {
                message = unconfirmed.isEmpty ? "Set up for recording. The Mixer read back every change." : Self.unconfirmedMessage(unconfirmed)
            }
        } catch let error as NotWritten {
            snapshot = earlier
            unconfirmed = []
            message = "Couldn't set it up: \(reason(error)) Nothing was written."
        } catch {
            unconfirmed = []
            message = isRecording() ? Self.takeStartedDuringWrite : "Couldn't set it up: \(reason(error)) Undo puts back what was there."
        }
    }

    /// Writes the routing from before the first set up back, on the connection it was read on. After a reconnect it writes
    /// nothing: it reads the Mixer again, refuses one that doesn't match (`undoRefusal`), and otherwise offers the changes to
    /// confirm, as `undoConfirmation`. Refused during a Take; never reports success when a Take started meanwhile.
    public func undo() async {
        guard !isWriting, let snapshot else { return }
        undoConfirmation = nil
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        isWriting = true
        defer { isWriting = false }
        if await putBack(snapshot.putBack, on: snapshot.connection) { return }
        guard let (fresh, connection) = await readAgain() else { return }
        if let refusal = Self.undoRefusal(of: snapshot, for: fresh, on: connection) {
            message = refusal
            return
        }
        guard let changes = snapshot.putBack.changes(from: fresh), !changes.isEmpty else {
            self.snapshot = nil
            message = Self.alreadyPutBack
            return
        }
        undoConfirmation = UndoConfirmation(confirmation: Confirmation(current: fresh, changes: changes, connection: connection))
        message = nil
    }

    /// Writes the changes the operator confirmed for Undo, after reading the routing again: only on the connection they were
    /// read on, and only while the routing is still as the sheet showed it.
    public func undo(_ confirmed: UndoConfirmation) async {
        guard !isWriting, canUndo else { return }
        undoConfirmation = nil
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        isWriting = true
        defer { isWriting = false }
        guard let (fresh, connection) = await readAgain() else { return }
        guard connection == confirmed.confirmation.connection else {
            message = Self.reconnectedDuringUndo
            return
        }
        guard fresh == confirmed.confirmation.current else {
            message = Self.changedDuringUndo
            return
        }
        if await !putBack(confirmed.confirmation.changes, on: connection) {
            message = Self.reconnectedDuringUndo
        }
    }

    /// The routing and the connection as they are right before a write; nil, with the message, when the Mixer doesn't answer
    /// or a Take started.
    private func readAgain() async -> (routing: USBSendRouting, connection: MixerConnection)? {
        do {
            let fresh = try await read()
            guard isRecording() else { return fresh }
            message = Self.takeRunning
        } catch {
            message = "Couldn't read the routing before writing: \(reason(error)) Nothing was written."
        }
        return nil
    }

    /// Undo's write. False when `connection` is no longer the Mixer's: nothing was written.
    private func putBack(_ routing: USBSendRouting, on connection: MixerConnection) async -> Bool {
        do {
            guard let left = try await write(routing, connection) else { return false }
            unconfirmed = Self.usbChannels(of: left)
            if isRecording() {
                message = Self.takeStartedDuringWrite(unconfirmed: unconfirmed)
            } else if unconfirmed.isEmpty {
                snapshot = nil
                message = "Put back as it was."
            } else {
                message = Self.unconfirmedMessage(unconfirmed)
            }
        } catch {
            unconfirmed = []
            let failed = error is NotWritten ? "Couldn't put it back. Nothing was written." : "Couldn't put it back, and some of it may have been written."
            message = isRecording() ? Self.takeStartedDuringWrite : "\(failed) \(reason(error)) Tap Undo to try again."
        }
        return true
    }

    /// `describe`'s words for a failed read or write, as a sentence: another one follows it.
    private func reason(_ error: any Error) -> String {
        let words = describe((error as? NotWritten)?.reason ?? error)
        return words.hasSuffix(".") ? words : words + "."
    }
}
