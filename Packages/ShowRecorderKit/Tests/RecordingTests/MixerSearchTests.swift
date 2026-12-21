import MixerLink
@testable import Recording
import Testing

/// How Find Mixers and the Mixer session search (ShowKit 0.8.0, #92): every network when `MultiNetworkScanAvailability`
/// is on, one network, unbound, as before when it's off. Pure, so it runs on Linux too.
@Suite("Mixer search: every network or one")
struct MixerSearchTests {
    static let wifi = NetworkInterface(name: "en0", kind: .wifi, address: "192.168.1.23", netmask: "255.255.255.0", label: "Wi-Fi")
    static let usb = NetworkInterface(name: "en2", kind: .wiredEthernet, address: "10.0.0.2", netmask: "255.255.255.0", label: "USB Ethernet")
    static let selfAssigned = NetworkInterface(name: "en3", kind: .wiredEthernet, address: "169.254.10.4", netmask: "255.255.0.0",
                                               label: "USB Ethernet")
    static let oneRange = ScanRange(address: "192.168.1.23", netmask: "255.255.255.0")!

    static let everyNetwork = ScanPlan(
        networks: [ScanNetwork(interface: usb, range: ScanRange(address: usb.address, netmask: usb.netmask)!),
                   ScanNetwork(interface: wifi, range: ScanRange(address: wifi.address, netmask: wifi.netmask)!)],
        linkLocalOnly: [selfAssigned])

    /// Which search ran, and what it was given.
    enum Ran: Equatable {
        case everyNetwork(ScanPlan)
        case oneNetwork([String])
    }

    // MARK: The plan

    @Test("Rule on: the plan is every network the system reports, and the one-network range is never read")
    func planRuleOn() async {
        let plan = await MixerSearch.plan(everyNetwork: true, everyNetworkPlan: { Self.everyNetwork }, oneNetwork: {
            Issue.record("The one-network range was read with the rule on")
            return Self.oneRange
        })
        #expect(plan == Self.everyNetwork)
        #expect(MixerSearch.oneNetworkHosts(in: plan) == nil)
    }

    @Test("Rule off: the plan is the one network, as before, and the system's every-network plan is never asked")
    func planRuleOff() async {
        let plan = await MixerSearch.plan(everyNetwork: false, everyNetworkPlan: {
            Issue.record("The every-network plan was asked with the rule off")
            return Self.everyNetwork
        }, oneNetwork: { Self.oneRange })
        #expect(plan.networks.count == 1)
        #expect(plan.linkLocalOnly.isEmpty)
        #expect(MixerSearch.oneNetworkHosts(in: plan) == Self.oneRange.hosts)
    }

    @Test("Rule off with no network: an empty plan, so the session has nothing to ask, as before")
    func planRuleOffNoNetwork() async {
        let plan = await MixerSearch.plan(everyNetwork: false, everyNetworkPlan: { Self.everyNetwork }, oneNetwork: { nil })
        #expect(plan.networks.isEmpty)
        #expect(MixerSearch.oneNetworkHosts(in: plan) == nil)
    }

    @Test("The one-network plan names no interface, so nothing found on it is held to a network")
    func oneNetworkPlanIsUnbound() {
        let plan = MixerSearch.oneNetworkPlan(Self.oneRange)
        #expect(plan.networks.map(\.interface.name) == [""])
        #expect(plan.networks.first?.range == Self.oneRange)
    }

    @Test("A real plan of one network is searched bound, never taken for the one-network plan")
    func realSingleNetworkPlanIsBound() {
        let plan = ScanPlan(networks: [Self.everyNetwork.networks[1]])
        #expect(MixerSearch.oneNetworkHosts(in: plan) == nil)
    }

    // MARK: The scan

    @Test("Every-network plan: scanned bound, each network on its own interface")
    func scanEveryNetwork() async {
        let ran = await MixerSearch.scan(Self.everyNetwork, everyNetwork: { Ran.everyNetwork($0) }, oneNetwork: { Ran.oneNetwork($0) })
        #expect(ran == .everyNetwork(Self.everyNetwork))
    }

    @Test("One-network plan: its addresses scanned unbound, as before #92")
    func scanOneNetwork() async {
        let plan = MixerSearch.oneNetworkPlan(Self.oneRange)
        let ran = await MixerSearch.scan(plan, everyNetwork: { Ran.everyNetwork($0) }, oneNetwork: { Ran.oneNetwork($0) })
        #expect(ran == .oneNetwork(Self.oneRange.hosts))
    }

    // MARK: Find Mixers

    @Test("Rule on: each row names its network, so one desk on two networks gives two rows that differ")
    func rowNamesNetwork() {
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.usb, everyNetwork: true) == "10.0.0.21 · USB Ethernet")
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.wifi, everyNetwork: true) == "10.0.0.21 · Wi-Fi")
    }

    @Test("Rule off, or a row found on no named network: the address alone, as before")
    func rowAddressOnly() {
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.usb, everyNetwork: false) == "10.0.0.21")
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: nil, everyNetwork: true) == "10.0.0.21")
    }

    @Test("Rule on: a network with only a self-assigned address gets ShowKit's note, which says DHCP is needed")
    func notesRuleOn() {
        #expect(MixerSearch.notes(for: Self.everyNetwork, everyNetwork: true) == [Self.selfAssigned.noUsableAddressNote])
        #expect(Self.selfAssigned.noUsableAddressNote.contains("router or switch that hands out addresses"))
    }

    @Test("Rule off: no note, as before")
    func notesRuleOff() {
        #expect(MixerSearch.notes(for: Self.everyNetwork, everyNetwork: false).isEmpty)
    }

    @Test("Two self-assigned networks with the same label give one note, so Find Mixers never lists a note twice")
    func notesDeduplicated() {
        let other = NetworkInterface(name: "en4", kind: .wiredEthernet, address: "169.254.3.9", netmask: "255.255.0.0", label: "USB Ethernet")
        let wifi = NetworkInterface(name: "en0", kind: .wifi, address: "169.254.7.1", netmask: "255.255.0.0", label: "Wi-Fi")
        let plan = ScanPlan(linkLocalOnly: [Self.selfAssigned, other, wifi])
        #expect(MixerSearch.notes(for: plan, everyNetwork: true) == [Self.selfAssigned.noUsableAddressNote, wifi.noUsableAddressNote])
    }

    @Test("No note when every network has a usable address")
    func noNotes() {
        #expect(MixerSearch.notes(for: ScanPlan(networks: Self.everyNetwork.networks), everyNetwork: true).isEmpty)
    }
}
