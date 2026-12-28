import MixerLink

/// The platform Find Mixers words its notes for: a Mac clicks, a phone or tablet taps.
public enum FindMixersPlatform: Sendable {
    case iOS, macOS

    public static var current: FindMixersPlatform {
        #if os(macOS)
        .macOS
        #else
        .iOS
        #endif
    }
}

/// How Find Mixers and the Mixer session search for Mixers (ShowKit 0.8.0, #92), decided on each search by
/// `MultiNetworkScanAvailability`: every network the system reports, each scan held to its interface, when it's on; the
/// one network `ScanRange.currentNetwork()` gives, unbound, as before #92, when it's off.
///
/// The session is made once, at launch, before StoreKit has said whether this is a TestFlight build, so it always takes
/// ShowKit's `plan:`/`scan:` initializer and these choose on each call. With the rule off, the plan holds the one network
/// under an unnamed interface: its scan is the old unbound one, nothing found on it names a network, and so no Link is
/// held to one, exactly as with the one-network initializer.
public enum MixerSearch {
    /// The interface the one-network plan files its range under: it names no real network.
    static let unnamed = NetworkInterface(name: "", kind: .other, address: "", netmask: "", label: "")

    /// The networks to search: `everyNetworkPlan()` with the rule on, otherwise `oneNetwork()` as a one-network plan.
    /// Only the one asked for is read.
    public static func plan(
        everyNetwork: Bool, everyNetworkPlan: () async -> ScanPlan, oneNetwork: () -> ScanRange?
    ) async -> ScanPlan {
        everyNetwork ? await everyNetworkPlan() : oneNetworkPlan(oneNetwork())
    }

    /// The one network searched before #92, as a plan; an empty plan when there's none (Wi-Fi off, say).
    public static func oneNetworkPlan(_ range: ScanRange?) -> ScanPlan {
        ScanPlan(networks: range.map { [ScanNetwork(interface: unnamed, range: $0)] } ?? [])
    }

    /// The addresses to ask unbound when `plan` is the one-network plan; nil for a plan of real networks.
    public static func oneNetworkHosts(in plan: ScanPlan) -> [String]? {
        guard plan.networks.count == 1, let only = plan.networks.first, only.interface == unnamed else { return nil }
        return only.range.hosts
    }

    /// Scans `plan`: the one-network plan's addresses unbound with `oneNetwork` (`MixerScanner.scan(hosts:)`), any other
    /// plan with `everyNetwork` (`MixerScanner.scan(_:)`). The plan decides, so a rule switched on between the two never
    /// sends the unnamed interface to the bound scanner.
    public static func scan<Found>(
        _ plan: ScanPlan, everyNetwork: (ScanPlan) async -> Found, oneNetwork: ([String]) async -> Found
    ) async -> Found {
        if let hosts = oneNetworkHosts(in: plan) { return await oneNetwork(hosts) }
        return await everyNetwork(plan)
    }

    /// What Find Mixers shows beside a found Mixer's name: its address and, with every network searched, the network it
    /// answered on, so one desk seen on two networks gives two rows that read differently. `stacked` (accessibility text
    /// sizes) puts the network on its own line under the address, with no dot; otherwise both share one line.
    public static func rowValue(host: String, network: NetworkInterface?, everyNetwork: Bool, stacked: Bool = false) -> String {
        guard everyNetwork, let network, !network.label.isEmpty else { return host }
        if stacked { return "\(host)\n\(network.label)" }
        // A no-break space before the dot keeps it with the address when the row wraps at large text sizes.
        return "\(host)\u{00A0}· \(network.label)"
    }

    /// The notes Find Mixers shows for networks with only a self-assigned address, which are never scanned: ShowKit's
    /// approved wording ("… has no address, so Find Mixers can't search it. Connect the Mixer and this device to a
    /// router."). Each note once, in the plan's order: two adapters with the same label read the same, and Find Mixers
    /// keys the notes by their text. None with the rule off.
    public static func notes(for plan: ScanPlan, everyNetwork: Bool) -> [String] {
        guard everyNetwork else { return [] }
        var seen: Set<String> = []
        return plan.linkLocalOnly.map(\.noUsableAddressNote).filter { seen.insert($0).inserted }
    }

    // MARK: Wording

    /// The status row when a search ends with nothing found.
    public static let emptyStatus = "No Mixer answered."

    /// The footnote under `emptyStatus`. `deviceWord` is "iPhone", "iPad" or "Mac" (CONTEXT.md keeps "device" for
    /// storage). On iOS the first search is also the first local-network send, so it asks for Local Network access and
    /// the replies are lost while it asks; `FindMixersRetry` retries once then, so this shows only when the retry also
    /// found nothing, or the prompt was answered after it.
    public static func emptyFootnote(deviceWord: String, platform: FindMixersPlatform = .current) -> String {
        let settings = platform == .macOS ? "System Settings" : "Settings"
        return "Check this \(deviceWord) is on the Mixer's network and Local Network is on for ShowRecorder in \(settings)."
    }

    /// The row when a search ends with nothing found: `emptyStatus` with its footnote, or, when the system blocked the
    /// replies, ShowKit's `ScanReport.repliesBlockedNote` alone, since then nobody knows whether a Mixer answered.
    public static func emptyNote(
        repliesBlockedNote: String?, deviceWord: String, platform: FindMixersPlatform = .current
    ) -> (status: String?, footnote: String) {
        if let repliesBlockedNote { return (nil, repliesBlockedNote) }
        return (emptyStatus, emptyFootnote(deviceWord: deviceWord, platform: platform))
    }

    /// The note when this iPhone, iPad or Mac is on no network at all.
    public static let noNetworkNote = "Not on a Wi-Fi or Ethernet network."

    /// The note above the results when two Mixers of the Ready kind answered (#1018).
    public static func usbChoiceNote(platform: FindMixersPlatform = .current) -> String {
        let action = platform == .macOS ? "Click" : "Tap"
        return "More than one Mixer of this kind answered. \(action) the one plugged in by USB."
    }

    /// What VoiceOver hears when a search ends: what the screen shows. With no network that's its note (ShowKit's, for a
    /// network with only a self-assigned address, or `noNetworkNote`), never "No Mixer answered", since none was asked.
    /// When the system blocked the replies it's ShowKit's `repliesBlockedNote`, in place of "No Mixer answered".
    public static func announcement(
        foundCount: Int, noNetwork: Bool = false, notes: [String] = [], repliesBlockedNote: String? = nil
    ) -> String {
        if noNetwork { return notes.isEmpty ? noNetworkNote : notes.joined(separator: " ") }
        return switch foundCount {
        case 0: repliesBlockedNote ?? "No Mixer answered"
        case 1: "1 Mixer found"
        default: "\(foundCount) Mixers found"
        }
    }

    /// The model to show beside the desk name: none when the name already holds it (case-insensitive), so
    /// "Skeyelab XR18" is not "Skeyelab XR18 (XR18)".
    private static func extraModel(networkName: String, model: String) -> String? {
        let model = model.trimmingCharacters(in: .whitespaces)
        guard !model.isEmpty, networkName.range(of: model, options: .caseInsensitive) == nil else { return nil }
        return model
    }

    /// A found Mixer's name in Find Mixers: its desk name, with the model in brackets unless the name holds it.
    public static func rowTitle(networkName: String, model: String) -> String {
        guard let model = extraModel(networkName: networkName, model: model) else { return networkName }
        return networkName.isEmpty ? model : "\(networkName) (\(model))"
    }

    /// The VoiceOver label of a found Mixer's row, from the same fields: "FOH, XR18, at 192.168.1.146 on Wi-Fi",
    /// or "Skeyelab XR18, at 192.168.1.146 on Wi-Fi" when the desk name holds the model.
    public static func accessibilityLabel(
        networkName: String, model: String, host: String, network: NetworkInterface?, everyNetwork: Bool
    ) -> String {
        var parts = [networkName]
        if let model = extraModel(networkName: networkName, model: model) { parts.append(model) }
        var label = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        label += label.isEmpty ? "At \(host)" : ", at \(host)"
        if everyNetwork, let network, !network.label.isEmpty { label += " on \(network.label)" }
        return label
    }
}
