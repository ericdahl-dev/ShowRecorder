import Foundation
import MixerLink
import Observation

/// "Set it up for recording" (#1400): writes the standard routing over the Mixer Link, after showing the changes and
/// only once the operator confirms, and Undo puts the routing as it was back. Never during a Take: the recording would
/// change mid-Take.
///
/// The record screen keeps it, so closing the routing check loses nothing and Undo is still there when it opens again.
/// What is written is held to what the operator confirmed: right before writing, the routing is read again on the same
/// Mixer, and a Mixer Link that moved or a routing changed since the check writes nothing. Undo puts back that fresh
/// read, and only on the Mixer it was made on. While it reads and writes, no Take can start (`refusesTakeStart`). The
/// Mixer is reached through closures (the app gives them `USBRoutingControl`), so this builds and tests without a
/// network.
@MainActor
@Observable
public final class RoutingFix {
    /// What the last set up or Undo did, in plain words; nil before either.
    public private(set) var message: String?
    /// The USB Channels the Mixer didn't read back as written, last time.
    public private(set) var unconfirmed: [Int] = []
    /// A write is under way.
    public private(set) var isWriting = false
    /// The routing as it was before the first set up, whole, for Undo; nil when there is nothing to undo.
    public private(set) var undoRouting: USBSendRouting?
    /// The Mixer `undoRouting` was read on.
    @ObservationIgnored private var undoMixer: String?
    /// The changes as they are now, when the routing on the Mixer changed since the check: shown to confirm again.
    public private(set) var reconfirm: Confirmation?

    /// Whether a Take is running, starting or asked for (`takeUnderWay`), read before and after every read and write.
    @ObservationIgnored public var isRecording: () -> Bool = { false }
    /// The Mixer's address now.
    @ObservationIgnored public var address: () -> String = { "" }
    /// Reads the linked Mixer's routing (`USBRoutingControl.usbRouting`), right before writing.
    @ObservationIgnored public var read: () async throws -> (routing: USBSendRouting, connection: MixerConnection) = { throw NoMixer() }
    /// Writes a routing to the linked Mixer and returns what of it didn't read back (`USBRoutingControl.setUSBRouting`).
    @ObservationIgnored public var write: (USBSendRouting, MixerConnection) async throws -> USBSendRouting? = { _, _ in throw NoMixer() }
    /// A failed write's reason, in the app's words (`MixerLinkWording`).
    @ObservationIgnored public var describe: (any Error) -> String = { _ in "The Mixer didn't answer." }

    struct NoMixer: Error {}

    public init() {}

    public var canUndo: Bool { undoRouting != nil }

    /// What the operator confirms: the changes for the routing the check read, and the Mixer it read them on.
    public struct Confirmation: Equatable, Identifiable, Sendable {
        /// The routing as the check read it.
        public let current: USBSendRouting
        public let changes: USBSendRouting
        /// The Mixer connection the routing was read on.
        public let connection: MixerConnection

        public init(current: USBSendRouting, changes: USBSendRouting, connection: MixerConnection) {
            self.current = current
            self.changes = changes
            self.connection = connection
        }

        public var mixer: String { connection.identity.nameAndModel }

        /// The changes in plain words, as the confirm sheet shows them.
        public var lines: [String] { RoutingFix.changeLines(changes, from: current) }
        public var id: String { lines.joined(separator: "\n") }
    }

    /// Not asked yet: Undo writes without a word on whatever Mixer answers with the same name.
    public struct UndoConfirmation: Equatable, Sendable {
        public let confirmation: Confirmation
        public let address: String
        public var title: String { "" }
    }
    public var undoConfirmation: UndoConfirmation? { nil }
    public func undo(_ confirmed: UndoConfirmation) async {}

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

    /// The confirm sheet's note on Undo: with an earlier snapshot held, Undo puts back that one, not the routing now.
    public func undoNote(for confirmed: Confirmation) -> String {
        canUndo ? "Undo puts back the routing from before the first set-up." : "Undo puts the routing back as it is now."
    }

    nonisolated public static let busy = "Setting up the Mixer's USB routing. Try again in a moment."
    nonisolated static let takeRunning = "Not during a Take. Stop the Take first."
    nonisolated static let takeStartedDuringWrite = "A Take started while the routing was being written. Check that Take's Stems: some USB Channels may have changed partway through."
    /// A Take started during the write, with what the Mixer didn't read back, if anything.
    nonisolated static func takeStartedDuringWrite(unconfirmed: [Int]) -> String {
        unconfirmed.isEmpty ? takeStartedDuringWrite : "\(takeStartedDuringWrite) \(unconfirmedMessage(unconfirmed))"
    }
    nonisolated static let changedSinceCheck = "The routing on the Mixer changed since the check. Nothing was written: confirm the changes as they are now."
    nonisolated static func linkMoved(from mixer: String?) -> String {
        "The check read \(mixer ?? "no Mixer"), and the Mixer Link is on another Mixer now. Nothing was written: run the check again."
    }

    /// The writes that make `current` the standard routing, with `lastTwo` on the X Air (the X32 offers only the inputs
    /// there, #1406); nil when there is nothing to change.
    nonisolated public static func changes(to current: USBSendRouting, lastTwo: LastTwoUSBChannels) -> USBSendRouting? {
        let standard: USBSendRouting = switch current {
        case .xAir: .xAir(.standard(lastTwo: lastTwo))
        case .x32: .x32(.standard())
        }
        guard let changes = standard.changes(from: current), !changes.isEmpty else { return nil }
        return changes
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
                let usbs = Array((block * 8 + 1)...(block * 8 + 8))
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

    /// The USB Channels a routing's writes land on: the X Air's sends, the X32's blocks, and the user outs and ins those
    /// blocks carry in `written`.
    nonisolated static func usbChannels(of routing: USBSendRouting, written: USBSendRouting) -> [Int] {
        switch (routing, written) {
        case (.xAir(let left), _):
            return left.sends.keys.sorted()
        case (.x32(let left), .x32(let whole)):
            var usbs = Set(left.cardBlocks.keys.flatMap { block in (1...8).map { block * 8 + $0 } })
            for (block, bank) in whole.cardBlocks {
                if let outs = X32CardRouting.userOuts(ofBank: bank) {
                    for out in left.userOuts.keys where outs.contains(out) { usbs.insert(block * 8 + out - outs.lowerBound + 1) }
                }
                if let ins = X32CardRouting.userIns(ofBank: bank) {
                    for input in left.userIns.keys where ins.contains(input) { usbs.insert(block * 8 + input - ins.lowerBound + 1) }
                }
            }
            return usbs.sorted()
        case (.x32(let left), _):
            return left.cardBlocks.keys.sorted().flatMap { block in (1...8).map { block * 8 + $0 } }
        }
    }

    nonisolated static func unconfirmedMessage(_ usbs: [Int]) -> String {
        "Couldn't confirm \(RoutingCheck.usbList(usbs)): the Mixer didn't read \(usbs.count == 1 ? "it" : "them") back as written. Check \(usbs.count == 1 ? "it" : "them") on the Mixer, or try again."
    }

    /// Writes the changes the operator confirmed, after reading the routing again on the same Mixer: a Mixer Link that
    /// moved, or a routing changed since the check, writes nothing (a changed one is offered again, as `reconfirm`). The
    /// fresh read is kept for Undo, the first time on this Mixer (until an Undo succeeds), even when the write fails. Refused during a Take, and never reports
    /// success when one started meanwhile.
    public func setUp(_ confirmed: Confirmation, lastTwo: LastTwoUSBChannels) async {
        guard !isWriting else { return }
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        isWriting = true
        defer { isWriting = false }
        reconfirm = nil
        let fresh: USBSendRouting, connection: MixerConnection
        do {
            (fresh, connection) = try await read()
        } catch {
            message = "Couldn't read the routing before writing: \(describe(error)) Nothing was written."
            return
        }
        guard connection.identity.nameAndModel == confirmed.mixer else {
            message = Self.linkMoved(from: confirmed.mixer)
            return
        }
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        guard let changes = Self.changes(to: fresh, lastTwo: lastTwo) else {
            message = "Already set up for recording."
            return
        }
        guard fresh == confirmed.current, changes == confirmed.changes else {
            reconfirm = Confirmation(current: fresh, changes: changes, connection: connection)
            message = Self.changedSinceCheck
            return
        }
        // The earliest snapshot on this Mixer stays: a retry after "Couldn't confirm", or a second set up after another
        // last-two choice, would otherwise keep a half-written or already set-up routing for Undo.
        if undoRouting == nil || undoMixer != confirmed.mixer {
            undoRouting = fresh
            undoMixer = confirmed.mixer
        }
        do {
            let left = try await write(changes, connection) ?? changes
            unconfirmed = Self.usbChannels(of: left, written: changes)
            if isRecording() {
                message = Self.takeStartedDuringWrite(unconfirmed: unconfirmed)
            } else {
                message = unconfirmed.isEmpty ? "Set up for recording. The Mixer read back every change." : Self.unconfirmedMessage(unconfirmed)
            }
        } catch {
            unconfirmed = []
            message = isRecording() ? Self.takeStartedDuringWrite : "Couldn't set it up: \(describe(error)) Undo puts back what was there."
        }
    }

    /// Writes the routing from before the first set up on this Mixer back, whole. Refused during a Take, and on another Mixer; never
    /// reports success when a Take started meanwhile.
    public func undo() async {
        guard !isWriting, let previous = undoRouting else { return }
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        isWriting = true
        defer { isWriting = false }
        do {
            let connection = try await read().connection
            guard connection.identity.nameAndModel == undoMixer else {
                message = "Undo puts back the routing of \(undoMixer ?? "the Mixer it was set up on"), and the Mixer Link is on another Mixer now."
                return
            }
            let left = try await write(previous, connection) ?? previous
            unconfirmed = Self.usbChannels(of: left, written: previous)
            if isRecording() {
                message = Self.takeStartedDuringWrite(unconfirmed: unconfirmed)
            } else if unconfirmed.isEmpty {
                undoRouting = nil
                undoMixer = nil
                message = "Put back as it was."
            } else {
                message = Self.unconfirmedMessage(unconfirmed)
            }
        } catch {
            unconfirmed = []
            message = isRecording() ? Self.takeStartedDuringWrite : "Couldn't put it back: \(describe(error))"
        }
    }
}
