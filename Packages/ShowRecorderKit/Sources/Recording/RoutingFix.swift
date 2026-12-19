import Foundation
import MixerLink
import Observation

/// "Set it up for recording" (#1400): writes the standard routing over the Mixer Link, after showing the changes and
/// only once the operator confirms, and Undo puts the routing as it was back. Never during a Take: the recording would
/// change mid-Take.
///
/// The record screen keeps it, so closing the routing check loses nothing and Undo is still there when it opens again.
/// Undo belongs to the Mixer it was made on: on another Mixer it writes nothing. The Mixer is reached through closures
/// (the app gives them `USBRoutingControl`), so this builds and tests without a network.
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

    /// Whether the recorder is recording now, read right before every write.
    @ObservationIgnored public var isRecording: () -> Bool = { false }
    /// The linked Mixer now ("FOH · XR18"), nil while the Mixer Link is down.
    @ObservationIgnored public var mixerName: () -> String? = { nil }
    /// Writes a routing to the linked Mixer and returns what of it didn't read back (`USBRoutingControl.setUSBRouting`).
    @ObservationIgnored public var write: (USBSendRouting) async throws -> USBSendRouting = { _ in throw NoMixer() }
    /// A failed write's reason, in the app's words (`MixerLinkWording`).
    @ObservationIgnored public var describe: (any Error) -> String = { _ in "The Mixer didn't answer." }

    struct NoMixer: Error {}

    public init() {}

    public var canUndo: Bool { undoRouting != nil }

    nonisolated static let takeRunning = "Not during a Take. Stop the Take first."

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

    /// Writes the changes that make `current` the standard routing, keeping `current` for Undo (the first time, on this
    /// Mixer). Refused during a Take; a write that fails keeps `current` for Undo all the same.
    public func setUp(from current: USBSendRouting, lastTwo: LastTwoUSBChannels) async {
        guard !isWriting else { return }
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        guard let changes = Self.changes(to: current, lastTwo: lastTwo) else {
            message = "Already set up for recording."
            return
        }
        let mixer = mixerName()
        if undoRouting == nil || undoMixer != mixer {
            undoRouting = current
            undoMixer = mixer
        }
        isWriting = true
        defer { isWriting = false }
        do {
            let left = try await write(changes)
            unconfirmed = Self.usbChannels(of: left, written: changes)
            message = unconfirmed.isEmpty ? "Set up for recording. The Mixer read back every change." : Self.unconfirmedMessage(unconfirmed)
        } catch {
            unconfirmed = []
            message = "Couldn't set it up: \(describe(error)) Undo puts back what was there."
        }
    }

    /// Writes the routing as it was before the first set up back, whole. Refused during a Take, and on another Mixer.
    public func undo() async {
        guard !isWriting, let previous = undoRouting else { return }
        guard !isRecording() else {
            message = Self.takeRunning
            return
        }
        guard mixerName() == undoMixer else {
            message = "Undo puts back the routing of \(undoMixer ?? "the Mixer it was set up on"), and the Mixer Link is on another Mixer now."
            return
        }
        isWriting = true
        defer { isWriting = false }
        do {
            let left = try await write(previous)
            unconfirmed = Self.usbChannels(of: left, written: previous)
            if unconfirmed.isEmpty {
                undoRouting = nil
                undoMixer = nil
                message = "Put back as it was."
            } else {
                message = Self.unconfirmedMessage(unconfirmed)
            }
        } catch {
            unconfirmed = []
            message = "Couldn't put it back: \(describe(error))"
        }
    }
}
