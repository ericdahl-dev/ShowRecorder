import MixerLink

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
    /// answered on, so one desk seen on two networks gives two rows that read differently.
    public static func rowValue(host: String, network: NetworkInterface?, everyNetwork: Bool) -> String {
        guard everyNetwork, let network, !network.label.isEmpty else { return host }
        return "\(host) · \(network.label)"
    }

    /// The notes Find Mixers shows for networks with only a self-assigned address, which are never scanned: ShowKit's
    /// approved wording (a router or switch with DHCP is needed). Each note once, in the plan's order: two adapters with
    /// the same label read the same, and Find Mixers keys the notes by their text. None with the rule off.
    public static func notes(for plan: ScanPlan, everyNetwork: Bool) -> [String] {
        guard everyNetwork else { return [] }
        var seen: Set<String> = []
        return plan.linkLocalOnly.map(\.noUsableAddressNote).filter { seen.insert($0).inserted }
    }
}
