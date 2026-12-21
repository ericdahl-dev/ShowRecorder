import Foundation
import MixerLink

extension MixerSearch {
    /// The Mixer session the app builds (#92): ShowKit's `plan:`/`scan:` initializer, with `everyNetwork` read on each
    /// search. On, it searches `everyNetworkPlan()` with `scanEveryNetwork`, each network bound; off, the one network
    /// `oneNetwork()` gives with `scanOneNetwork`, unbound, as the one-network initializer did (the App Store build).
    /// Tests pass their own plan, network and scans; the app takes the defaults.
    ///
    /// - Parameters:
    ///   - everyNetwork: whether to search every network, read live: the app passes `MultiNetworkScanAvailability`,
    ///     whose StoreKit answer arrives after launch.
    ///   - checksUSBMixer: whether the linked Mixer is checked as the one plugged in by USB (#1018), read live.
    @MainActor
    public static func session(
        link: MixerLinkController = MixerLinkController(), store: UserDefaults = .standard,
        everyNetwork: @escaping @Sendable () -> Bool,
        checksUSBMixer: @escaping () -> Bool,
        everyNetworkPlan: @escaping @Sendable () async -> ScanPlan = { await ScanPlan.current() },
        // Deprecated in ShowKit 0.8.0, but ShowKit offers no other one-network call, and the rule-off path must keep it.
        oneNetwork: @escaping @Sendable () -> ScanRange? = { ScanRange.currentNetwork() },
        scanEveryNetwork: @escaping @Sendable (ScanPlan) async -> [FoundMixer] = { await MixerScanner.scan($0) },
        scanOneNetwork: @escaping @Sendable ([String]) async -> [FoundMixer] = { await MixerScanner.scan(hosts: $0) }
    ) -> MixerSession {
        MixerSession(
            link: link, store: store,
            plan: { await MixerSearch.plan(everyNetwork: everyNetwork(), everyNetworkPlan: everyNetworkPlan, oneNetwork: oneNetwork) },
            // RED (M1, to be undone): every plan, the rule-off one too, goes to the bound every-network scan.
            scan: { await scanEveryNetwork($0) },
            checksUSBMixer: checksUSBMixer)
    }
}
