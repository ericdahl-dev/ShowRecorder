import Foundation
import MixerLink

/// The routing check (#1400): what each USB Channel carries, as the Mixer reports it over the Mixer Link, and what is
/// wrong with that for a multitrack, in plain words. Pure judges over a `USBSendRouting` snapshot, as the Soundcheck's
/// are; reading and writing the routing is ShowKit's (`USBRoutingControl`).
///
/// For a multitrack each USB Channel should carry one input, taken before the fader. The standard routing is
/// ShowKit's: on the X Air USB 1-16 from channels 1-16 and USB 17-18 from the aux line in or the main mix
/// (`LastTwoUSBChannels`); on the X32 card outputs 1-32 from local inputs 1-32.
///
/// On the X32 a card output carrying a Mixer output can't be read as the main mix or as taken after a fader (#1406):
/// those USB Channels are reported as "can't check on X32 yet", never as fine.
public enum RoutingCheck {
    /// One USB Channel: what it carries, as a row of the check.
    public struct Row: Equatable, Sendable, Identifiable {
        public var usbChannel: Int
        /// "USB 1 ← Ch 1 Kick".
        public var label: String
        public var source: USBRouteSource
        /// Nil when the Mixer's tap point can't be read. Never read nil as "before the fader".
        public var tap: USBTapPoint?
        /// Whether it had signal in the test Take; nil when that isn't known.
        public var hadSignal: Bool?
        /// An X32 local input the model doesn't have (USB 17-32 on a 16-input model): it records nothing.
        public var isEmptySocket: Bool
        public var id: Int { usbChannel }

        public init(usbChannel: Int, label: String, source: USBRouteSource, tap: USBTapPoint?, hadSignal: Bool?, isEmptySocket: Bool) {
            self.usbChannel = usbChannel
            self.label = label
            self.source = source
            self.tap = tap
            self.hadSignal = hadSignal
            self.isEmptySocket = isEmptySocket
        }
    }

    /// What's wrong with some USB Channels, what can't be checked on them, or how they differ from the standard and
    /// still record fine, in plain words.
    public struct Problem: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// The main mix, where one input belongs.
            case mainMix
            /// Nothing: an X32 user out set to OFF.
            case nothing
            /// An X32 local input the model doesn't have, away from where the standard routing puts it.
            case emptySockets
            /// Taken after the fader: the fader and the mute change the recording.
            case afterFader
            /// Before the fader, but follows the mute (the X Air's "+M" taps).
            case followsMute
            /// Anything else that isn't the standard routing.
            case differs
            /// An X32 Mixer output (or a source with no confirmed list): whether it is the main mix, or taken after a
            /// fader, can't be read yet (#1406).
            case cantCheckOnX32
            /// A note, not a problem: the right input on the X Air, at another tap before the fader that doesn't
            /// follow the mute (IN, PREEQ, POSTEQ or PRE where the standard has AIN).
            case otherTap
            /// A note, not a problem: the right local input on the X32, through user outs instead of directly.
            case throughUserOuts
        }

        public var kind: Kind
        /// In order, from 1.
        public var usbChannels: [Int]
        public var message: String

        public init(kind: Kind, usbChannels: [Int], message: String) {
            self.kind = kind
            self.usbChannels = usbChannels
            self.message = message
        }
    }

    public struct Report: Equatable, Sendable {
        public var rows: [Row]
        /// What's wrong, in the order the check lists it.
        public var problems: [Problem]
        /// What can't be checked yet (X32 only). Not a fault, and not a pass either.
        public var cantCheck: [Problem]
        /// Off the standard routing, but records fine: the right input by another way (`otherTap`, `throughUserOuts`).
        /// Never a fault, and never in the way of `isFine`. "Set it up for recording" still offers the standard.
        public var notes: [Problem] = []

        /// Only when there is a routing to judge, nothing is wrong and nothing went unchecked. Notes don't count.
        public var isFine: Bool { !rows.isEmpty && problems.isEmpty && cantCheck.isEmpty }
    }

    /// Judges `routing` for a multitrack.
    ///
    /// - Parameters:
    ///   - lastTwo: the choice for the X Air's USB 17-18. The X32 offers only the inputs there (#1406), so it is
    ///     ignored for an X32 routing.
    ///   - names: USB Channel to the name the Mixer has for what it carries. Leave out a channel with no Mixer name
    ///     (`Source.hasMixerName`), or its row reads "Ch 1 USB 01".
    ///   - localInputs: how many local inputs the X32 model has (`x32LocalInputs(model:)`), nil when not known. With
    ///     16, the standard routing's USB 17-32 are empty sockets and not a fault.
    ///   - withSignal: the USB Channels that had signal in the test Take, nil when that isn't known.
    public static func judge(
        _ routing: USBSendRouting, lastTwo: LastTwoUSBChannels = .inputs, names: [Int: String] = [:], localInputs: Int? = nil,
        withSignal: Set<Int>? = nil
    ) -> Report {
        let isXAir: Bool
        let differing: Set<Int>
        // Notes: USB Channel to the X Air tap it uses and the standard's; USB Channel to the X32 user out it goes through.
        var otherTaps: [Int: (tap: Int, standard: Int)] = [:]
        var userOutsCarried: [Int: Int] = [:]
        switch routing {
        case .xAir(let read):
            isXAir = true
            let standard = XAirUSBRouting.standard(lastTwo: lastTwo)
            differing = Set(standard.changes(from: read).sends.keys)
            for usb in differing {
                guard let send = read.sends[usb], let wanted = standard.sends[usb], send.source == wanted.source,
                      let tap = XAirUSBRouting.tap(ofNumber: send.tap), !tap.isAfterFader, !tap.followsMute else { continue }
                otherTaps[usb] = (send.tap, wanted.tap)
            }
        case .x32(let read):
            isXAir = false
            // The standard routing is blocks only: a block that differs differs on all eight of its card outputs.
            differing = Set(X32CardRouting.standard().changes(from: read).cardBlocks.keys.flatMap { block in (1...8).map { block * 8 + $0 } })
            for (block, bank) in read.cardBlocks where (0...3).contains(block) {
                guard let outs = X32CardRouting.userOuts(ofBank: bank) else { continue }
                for slot in 1...8 {
                    let usb = block * 8 + slot, out = outs.lowerBound + slot - 1
                    // The standard's card output N carries local input N.
                    if read.userOuts[out].map(X32CardRouting.userOutSource(ofNumber:)) == .localInput(usb) { userOutsCarried[usb] = out }
                }
            }
        }
        let routes = routing.channels

        func isEmptySocket(_ source: USBRouteSource) -> Bool {
            guard !isXAir, let localInputs, case .localInput(let input) = source else { return false }
            return input > localInputs
        }

        let rows = routes.map { route in
            Row(usbChannel: route.usbChannel, label: label(route, isXAir: isXAir, name: names[route.usbChannel]), source: route.source,
                tap: route.tap, hadSignal: withSignal.map { $0.contains(route.usbChannel) }, isEmptySocket: isEmptySocket(route.source))
        }

        var mainMix: [Int] = [], nothing: [Int] = [], emptySockets: [Int] = [], cantCheck: [Int] = []
        var afterFader: [Int] = [], afterMainFader: [Int] = [], followsMute: [Int] = [], followsMainMute: [Int] = []
        for route in routes {
            let usb = route.usbChannel
            let isMain = route.source == .mainLeft || route.source == .mainRight
            if isMain && differing.contains(usb) && !isExpectedMain(usb: usb, isXAir: isXAir, lastTwo: lastTwo) {
                mainMix.append(usb)
                continue
            }
            if route.source == .off {
                nothing.append(usb)
                continue
            }
            if !isXAir && cannotRead(route.source) {
                cantCheck.append(usb)
                continue
            }
            if isEmptySocket(route.source) && differing.contains(usb) {
                emptySockets.append(usb)
                continue
            }
            guard let tap = route.tap, takesAnInput(route.source) || isMain else { continue }
            if tap.isAfterFader {
                if isMain { afterMainFader.append(usb) } else { afterFader.append(usb) }
            } else if tap.followsMute {
                if isMain { followsMainMute.append(usb) } else { followsMute.append(usb) }
            }
        }
        // A user out on a local input this model doesn't have records nothing: that is the problem, not a note.
        for usb in emptySockets { userOutsCarried[usb] = nil }
        let named = Set(mainMix + nothing + emptySockets + cantCheck + afterFader + afterMainFader + followsMute + followsMainMute
                        + otherTaps.keys + userOutsCarried.keys)
        let differs = differing.subtracting(named).filter { usb in routes.contains { $0.usbChannel == usb } }.sorted()

        var problems: [Problem] = []
        if !mainMix.isEmpty {
            let all = mainMix.count == routes.count
            let message = all
                ? "\(usbList(mainMix)) all carry the main mix. For a multitrack, each should carry one input."
                : mainMix.count == 1
                    ? "\(usbList(mainMix)) carries the main mix. For a multitrack, it should carry one input."
                    : "\(usbList(mainMix)) carry the main mix. For a multitrack, each should carry one input."
            problems.append(Problem(kind: .mainMix, usbChannels: mainMix, message: message))
        }
        if !nothing.isEmpty {
            problems.append(Problem(kind: .nothing, usbChannels: nothing,
                                    message: "\(usbList(nothing)) \(nothing.count == 1 ? "carries" : "carry") nothing."))
        }
        if !emptySockets.isEmpty {
            let message = emptySockets.count == 1
                ? "\(usbList(emptySockets)) carries an input this Mixer doesn't have, so it records nothing."
                : "\(usbList(emptySockets)) carry inputs this Mixer doesn't have, so they record nothing."
            problems.append(Problem(kind: .emptySockets, usbChannels: emptySockets, message: message))
        }
        if !afterFader.isEmpty {
            let message = afterFader.count == 1
                ? "\(usbList(afterFader)) is taken after the fader, so muting the channel mutes the recording."
                : "\(usbList(afterFader)) are taken after the fader, so muting a channel mutes its recording."
            problems.append(Problem(kind: .afterFader, usbChannels: afterFader, message: message))
        }
        if !afterMainFader.isEmpty {
            problems.append(Problem(kind: .afterFader, usbChannels: afterMainFader,
                                    message: "\(usbList(afterMainFader)) \(afterMainFader.count == 1 ? "is" : "are") taken after the main fader, so moving it changes the recording."))
        }
        if !followsMute.isEmpty {
            let message = followsMute.count == 1
                ? "\(usbList(followsMute)) follows the channel's mute, so muting the channel mutes the recording."
                : "\(usbList(followsMute)) follow their channels' mutes, so muting a channel mutes its recording."
            problems.append(Problem(kind: .followsMute, usbChannels: followsMute, message: message))
        }
        if !followsMainMute.isEmpty {
            problems.append(Problem(kind: .followsMute, usbChannels: followsMainMute,
                                    message: "\(usbList(followsMainMute)) \(followsMainMute.count == 1 ? "follows" : "follow") the main mute, so muting the main mix mutes the recording."))
        }
        if !differs.isEmpty {
            problems.append(Problem(kind: .differs, usbChannels: differs,
                                    message: "\(usbList(differs)) \(differs.count == 1 ? "differs" : "differ") from the standard multitrack routing."))
        }

        // One line per run of USB Channels, so a bank and a user out far apart read as two.
        let cantCheckLines = runs(cantCheck).map { run in
            Problem(kind: .cantCheckOnX32, usbChannels: run, message: run.count == 1
                ? "\(usbList(run)): can't check on X32 yet whether it carries the main mix or is taken after the fader."
                : "\(usbList(run)): can't check on X32 yet whether they carry the main mix or are taken after the fader.")
        }
        var notes: [Problem] = []
        // One note per tap, in the Mixer's order of taps.
        for (tap, standardTap) in Set(otherTaps.values.map { [$0.tap, $0.standard] }).sorted(by: { $0.lexicographicallyPrecedes($1) }).map({ ($0[0], $0[1]) }) {
            let usbs = otherTaps.filter { $0.value.tap == tap && $0.value.standard == standardTap }.keys.sorted()
            notes.append(Problem(kind: .otherTap, usbChannels: usbs,
                                 message: "\(usbList(usbs)) \(usbs.count == 1 ? "uses" : "use") the \(xAirTapName(tap)) tap; the standard is \(xAirTapName(standardTap))."))
        }
        // One note per block of eight, as the Mixer routes them.
        for block in Set(userOutsCarried.keys.map { ($0 - 1) / 8 }).sorted() {
            let usbs = userOutsCarried.keys.filter { ($0 - 1) / 8 == block }.sorted()
            let outs = usbs.compactMap { userOutsCarried[$0] }
            notes.append(Problem(kind: .throughUserOuts, usbChannels: usbs, message: usbs.count == 1
                ? "\(usbList(usbs)) goes through user out \(numberList(outs)); the standard takes Local In \(numberList(usbs)) directly."
                : "\(usbList(usbs)) go through user outs \(numberList(outs)); the standard takes Local In \(numberList(usbs)) directly."))
        }
        return Report(rows: rows, problems: problems, cantCheck: cantCheckLines, notes: notes)
    }

    /// The X Air's tap names, as X AIR Edit shows them.
    static func xAirTapName(_ tap: Int) -> String {
        let names = ["AIN", "AIN+M", "IN", "IN+M", "PREEQ", "PREEQ+M", "POSTEQ", "POSTEQ+M", "PRE", "PRE+M", "POST"]
        return names.indices.contains(tap) ? names[tap] : "tap \(tap)"
    }

    // MARK: The screen

    /// What the screen opens with: what a multitrack needs, in the glossary's words.
    public static let explanation = "Each USB Channel becomes one Stem. For a multitrack, each should carry one input from the Mixer, taken before the fader."

    /// The Mixer's USB routing, as the app could read it.
    public enum Reading: Equatable, Sendable {
        case routing(USBSendRouting)
        /// The Mixer was asked and didn't answer all of it; why, in the app's words (`MixerLinkWording`).
        case unreadable(String)
        /// No Mixer whose routing ShowRecorder reads: a WING, another interface, or no Mixer Link.
        case notOffered
        /// A Mixer whose routing ShowRecorder reads, but several of its kind are on the network and none is picked as
        /// the one plugged in by USB (#1018): `count` of them.
        case mixerUnsure(count: Int)
        /// A Mixer whose routing ShowRecorder reads, while the network is still asked for others of its kind (#1018).
        case checkingOtherMixers
    }

    /// One USB Channel without a routing: its name and whether it carried signal in the test Take.
    public struct SignalRow: Equatable, Sendable, Identifiable {
        public var usbChannel: Int
        /// "USB 1 Kick".
        public var label: String
        public var hadSignal: Bool?
        public var id: Int { usbChannel }

        public init(usbChannel: Int, label: String, hadSignal: Bool?) {
            self.usbChannel = usbChannel
            self.label = label
            self.hadSignal = hadSignal
        }
    }

    /// What the Soundcheck hands the screen: the routing as read, its report when there is one, each USB Channel's
    /// signal for when there isn't, and the connection the routing was read on, so nothing is written on another one.
    public struct Outcome: Equatable, Sendable {
        public var reading: Reading
        public var report: Report?
        public var signalRows: [SignalRow]
        /// The Mixer connection the routing was read on; nil when no routing was read.
        public var connection: MixerConnection?

        public init(reading: Reading, report: Report?, signalRows: [SignalRow], connection: MixerConnection? = nil) {
            self.reading = reading
            self.report = report
            self.signalRows = signalRows
            self.connection = connection
        }
    }

    static let linkMovedDuringRead = "The Mixer Link moved to another Mixer while the routing was being read. Run the check again."

    /// Reads the routing, with the connection it was read on. A Mixer Link that moves to another Mixer during the read
    /// gives no routing: it can't be told which Mixer answered.
    @MainActor
    public static func read(
        _ read: () async -> (reading: Reading, connection: MixerConnection?), mixerName: () -> String?
    ) async -> (reading: Reading, connection: MixerConnection?) {
        let before = mixerName()
        let result = await read()
        guard before == mixerName() else { return (.unreadable(linkMovedDuringRead), nil) }
        return result
    }

    /// The all-clear, only for a fine routing with no notes: with notes it would say more than the check found.
    public static func allClear(_ report: Report) -> String? {
        report.isFine && report.notes.isEmpty ? "The routing check found nothing wrong." : nil
    }

    /// The heading the notes go under on the routing check's screen.
    public static let notesHeading = "Differs from the standard, but records fine"

    /// The report for a routing read; nil when there's no routing to judge.
    public static func check(
        _ reading: Reading, lastTwo: LastTwoUSBChannels = .inputs, names: [Int: String] = [:], localInputs: Int? = nil,
        withSignal: Set<Int>? = nil
    ) -> Report? {
        guard case .routing(let routing) = reading else { return nil }
        return judge(routing, lastTwo: lastTwo, names: names, localInputs: localInputs, withSignal: withSignal)
    }

    /// Why there are no routing rows, and what's shown instead; nil when there is a routing.
    public static func fallbackMessage(_ reading: Reading) -> String? {
        let instead = "Below is what each USB Channel carried in the test Take. The recording guide shows how to set the Mixer up for a multitrack."
        switch reading {
        case .routing: return nil
        case .notOffered: return "ShowRecorder can't read this Mixer's USB routing. \(instead)"
        case .unreadable(let why): return "Couldn't read the Mixer's USB routing: \(why) \(instead)"
        case .mixerUnsure(let count):
            return "\(count) Mixers of this kind are on the network. The routing check reads the USB routing only on the one plugged in by USB: tap Find Mixers and pick it, then Check Again."
        case .checkingOtherMixers:
            return "Looking for other Mixers of this kind on the network. The routing check can read the USB routing in a few seconds: tap Check Again then."
        }
    }

    /// Whether the screen offers Find Mixers and Check Again: the routing can be read once the Mixer plugged in by USB
    /// is known.
    public static func offersFindMixers(_ reading: Reading) -> Bool {
        switch reading {
        case .mixerUnsure, .checkingOtherMixers: true
        case .routing, .unreadable, .notOffered: false
        }
    }

    /// Why the Soundcheck's USB Routing step couldn't check the routing, said after the signal; nil when it was read.
    /// The step then warns instead of passing.
    public static func notCheckedMessage(_ reading: Reading) -> String? {
        let lead = "The USB routing wasn't checked:"
        switch reading {
        case .routing: return nil
        case .unreadable(let why): return "\(lead) \(why)"
        case .notOffered: return "\(lead) ShowRecorder can't read this Mixer's USB routing. The routing check shows how to check it on the Mixer."
        case .mixerUnsure(let count):
            return "\(lead) \(count) Mixers of this kind are on the network. Tap Find Mixers in Settings › Mixer Link, pick the one plugged in by USB, and run the Soundcheck again."
        case .checkingOtherMixers:
            return "\(lead) ShowRecorder is still looking for other Mixers of this kind on the network. Run the Soundcheck again in a few seconds."
        }
    }

    /// One row per USB Channel the input sends, from the test Take alone.
    public static func signalRows(usbChannelCount: Int, names: [Int: String], withSignal: Set<Int>?) -> [SignalRow] {
        guard usbChannelCount > 0 else { return [] }
        return (1...usbChannelCount).map { usb in
            let name = names[usb]?.trimmingCharacters(in: .whitespaces) ?? ""
            return SignalRow(usbChannel: usb, label: name.isEmpty ? "USB \(usb)" : "USB \(usb) \(name)", hadSignal: withSignal.map { $0.contains(usb) })
        }
    }

    /// The Mixer's recording guide on showrecorder.app (`slug`, as the site names it), or the guides page; tagged like
    /// Settings' Help link, so PostHog shows the visit came from the app.
    public static func guideURL(slug: String?) -> URL {
        let path = slug.map { "/guides/record/\($0)" } ?? "/guides/record"
        return URL(string: "https://showrecorder.app\(path)?utm_source=app&utm_campaign=routing-check")!
    }

    /// How many local inputs an X32 or M32 model has, from the model it names itself in `/xinfo`: 32 on the X32 and
    /// M32, 16 on the X32 Compact ("X32C"), Producer ("X32P") and Rack ("X32RACK") and the M32R. Nil for any other
    /// model, the X32 Core and M32C included: only the X32's model name has been seen from a real desk (#199).
    public static func x32LocalInputs(model: String) -> Int? {
        switch model.uppercased() {
        case "X32", "M32": 32
        case "X32C", "X32P", "X32RACK", "M32R": 16
        default: nil
        }
    }

    /// "USB 3", "USB 17-18", "USB 1-4 and 9", "USB 1, 3 and 5-8".
    public static func usbList(_ usbChannels: [Int]) -> String {
        usbChannels.isEmpty ? "USB" : "USB " + numberList(usbChannels)
    }

    /// "3", "17-18", "1-4 and 9", "1, 3 and 5-8".
    static func numberList(_ numbers: [Int]) -> String {
        let parts = runs(numbers).map { $0.count == 1 ? "\($0[0])" : "\($0.first!)-\($0.last!)" }
        guard let last = parts.last else { return "" }
        let rest = parts.dropLast()
        return rest.isEmpty ? last : "\(rest.joined(separator: ", ")) and \(last)"
    }

    /// "USB 1 ← Ch 1 Kick": the USB Channel, what the Mixer routes to it, and the name it has for that.
    public static func label(_ route: USBChannelRoute, isXAir: Bool, name: String?) -> String {
        let carried = describe(route.source, isXAir: isXAir)
        guard route.source != .off, let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            return "USB \(route.usbChannel) ← \(carried)"
        }
        return "USB \(route.usbChannel) ← \(carried) \(name)"
    }

    /// What a source is called on a row.
    static func describe(_ source: USBRouteSource, isXAir: Bool) -> String {
        switch source {
        case .channel(let n): "Ch \(n)"
        case .localInput(let n): "Local In \(n)"
        case .auxIn(let n): isXAir ? (n == 1 ? "Aux in L" : "Aux in R") : "Aux in \(n)"
        case .mainLeft: "Main L"
        case .mainRight: "Main R"
        case .bus(let n): "Bus \(n)"
        case .fxReturn(let n, let right): "FX \(n) return \(right ? "R" : "L")"
        case .fxSend(let n): "FX send \(n)"
        case .aes50A(let n): "AES50 A \(n)"
        case .aes50B(let n): "AES50 B \(n)"
        case .cardInput(let n): "Card input \(n)"
        case .output(let n): "Output \(n)"
        case .ultranet(let n): "Ultranet \(n)"
        case .auxOut(let n): "Aux out \(n)"
        case .monitorLeft: "Monitor L"
        case .monitorRight: "Monitor R"
        case .talkback(let external): external ? "Talkback (external)" : "Talkback"
        case .userOut(let n): "User out \(n)"
        case .userIn(let n): "User in \(n)"
        case .off: "Nothing"
        case .x32Bank(let bank, let slot): "Card bank \(bank), slot \(slot)"
        case .unknown(let n): "Source \(n)"
        }
    }

    /// The main mix where the standard routing puts it: the X Air's USB 17-18 when that is the choice.
    private static func isExpectedMain(usb: Int, isXAir: Bool, lastTwo: LastTwoUSBChannels) -> Bool {
        isXAir && lastTwo == .mainMix && (usb == 17 || usb == 18)
    }

    /// One input, whose tap point says whether its channel's fader or mute reaches the recording.
    private static func takesAnInput(_ source: USBRouteSource) -> Bool {
        switch source {
        case .channel, .localInput, .auxIn, .aes50A, .aes50B, .cardInput: true
        default: false
        }
    }

    /// X32 sources whose content can't be read: a Mixer output, Ultranet, the aux and monitor outs (mixes, whose source
    /// list isn't confirmed, #1406), a bank with no confirmed list, a user out or in not read, and a number not known.
    private static func cannotRead(_ source: USBRouteSource) -> Bool {
        switch source {
        case .output, .ultranet, .auxOut, .monitorLeft, .monitorRight, .x32Bank, .userOut, .userIn, .unknown: true
        default: false
        }
    }

    /// Consecutive runs, in order: [1, 2, 3, 9] as [[1, 2, 3], [9]].
    private static func runs(_ usbChannels: [Int]) -> [[Int]] {
        var runs: [[Int]] = []
        for usb in Set(usbChannels).sorted() {
            if let last = runs.last?.last, last + 1 == usb { runs[runs.count - 1].append(usb) } else { runs.append([usb]) }
        }
        return runs
    }
}
