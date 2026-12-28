import Darwin
import MixerLink
@testable import Recording
import Testing

/// How Find Mixers and the Mixer session search (ShowKit 0.8.0, #92): every network when `MultiNetworkScanAvailability`
/// is on, one network, unbound, as before when it's off.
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
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.usb, everyNetwork: true) == "10.0.0.21\u{00A0}· USB Ethernet")
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.wifi, everyNetwork: true) == "10.0.0.21\u{00A0}· Wi-Fi")
    }

    @Test("Rule off, or a row found on no named network: the address alone, as before")
    func rowAddressOnly() {
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.usb, everyNetwork: false) == "10.0.0.21")
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: nil, everyNetwork: true) == "10.0.0.21")
    }

    @Test("Rule on: a network with only a self-assigned address gets ShowKit's note, which says a router is needed")
    func notesRuleOn() {
        #expect(MixerSearch.notes(for: Self.everyNetwork, everyNetwork: true) == [Self.selfAssigned.noUsableAddressNote])
        #expect(Self.selfAssigned.noUsableAddressNote
            == "USB Ethernet has no address, so Find Mixers can't search it. Connect the Mixer and this device to a router.")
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

    // MARK: Find Mixers wording (search UX)

    @Test("The address and its dot stay together when the row wraps: a no-break space before the dot")
    func rowKeepsDotWithAddress() {
        let value = MixerSearch.rowValue(host: "192.168.1.146", network: Self.wifi, everyNetwork: true)
        #expect(value.contains("192.168.1.146\u{00A0}· "))
        #expect(!value.contains("146 ·"))
    }

    @Test("Nothing answered: a status line")
    func emptyStatusLine() {
        #expect(MixerSearch.emptyStatus == "No Mixer answered.")
    }

    @Test("The footnote names the hardware and points to Settings on an iPhone or iPad")
    func emptyFootnoteIOS() {
        #expect(MixerSearch.emptyFootnote(deviceWord: "iPhone", platform: .iOS)
            == "Check this iPhone is on the Mixer's network and Local Network is on for ShowRecorder in Settings.")
        #expect(MixerSearch.emptyFootnote(deviceWord: "iPad", platform: .iOS)
            == "Check this iPad is on the Mixer's network and Local Network is on for ShowRecorder in Settings.")
    }

    @Test("On a Mac the footnote points to System Settings")
    func emptyFootnoteMac() {
        #expect(MixerSearch.emptyFootnote(deviceWord: "Mac", platform: .macOS)
            == "Check this Mac is on the Mixer's network and Local Network is on for ShowRecorder in System Settings.")
    }

    @Test("The footnotes have no em dash")
    func footnotesHaveNoEmDash() {
        for platform in [FindMixersPlatform.iOS, .macOS] {
            #expect(!MixerSearch.emptyFootnote(deviceWord: "Mac", platform: platform).contains("\u{2014}"))
        }
    }

    @Test("VoiceOver hears the result when a search ends: none, one, several")
    func resultAnnouncement() {
        #expect(MixerSearch.announcement(foundCount: 0) == "No Mixer answered")
        #expect(MixerSearch.announcement(foundCount: 1) == "1 Mixer found")
        #expect(MixerSearch.announcement(foundCount: 2) == "2 Mixers found")
        #expect(MixerSearch.announcement(foundCount: 5) == "5 Mixers found")
    }

    @Test("A model the desk name already holds is not repeated, in any case")
    func modelNotRepeated() {
        #expect(MixerSearch.rowTitle(networkName: "Skeyelab XR18", model: "XR18") == "Skeyelab XR18")
        #expect(MixerSearch.rowTitle(networkName: "skeyelab xr18", model: "XR18") == "skeyelab xr18")
        #expect(MixerSearch.rowTitle(networkName: "Skeyelab xr18", model: "XR18") == "Skeyelab xr18")
    }

    @Test("A model the desk name lacks is shown in brackets")
    func modelShownWhenNew() {
        #expect(MixerSearch.rowTitle(networkName: "FOH", model: "XR18") == "FOH (XR18)")
    }

    @Test("The result row reads its desk, model, address and network to VoiceOver")
    func resultAccessibilityLabel() {
        #expect(MixerSearch.accessibilityLabel(networkName: "Skeyelab XR18", model: "XR18", host: "192.168.1.146",
                                               network: Self.wifi, everyNetwork: true)
            == "Skeyelab XR18, at 192.168.1.146 on Wi-Fi")
        #expect(MixerSearch.accessibilityLabel(networkName: "FOH", model: "XR18", host: "192.168.1.146",
                                               network: Self.wifi, everyNetwork: true)
            == "FOH, XR18, at 192.168.1.146 on Wi-Fi")
    }

    @Test("The result row label names no network with one network searched, or none found")
    func resultAccessibilityLabelWithoutNetwork() {
        #expect(MixerSearch.accessibilityLabel(networkName: "FOH", model: "XR18", host: "10.0.0.21", network: Self.usb, everyNetwork: false)
            == "FOH, XR18, at 10.0.0.21")
        #expect(MixerSearch.accessibilityLabel(networkName: "FOH", model: "XR18", host: "10.0.0.21", network: nil, everyNetwork: true)
            == "FOH, XR18, at 10.0.0.21")
    }

    // MARK: #1470 follow-ups

    @Test("At accessibility text sizes the network goes on its own line under the address, with no dot")
    func rowStackedAtAccessibilitySizes() {
        #expect(MixerSearch.rowValue(host: "192.168.1.146", network: Self.wifi, everyNetwork: true, stacked: true)
            == "192.168.1.146\nWi-Fi")
    }

    @Test("At normal text sizes the row keeps address and network on one line")
    func rowOneLineAtNormalSizes() {
        #expect(MixerSearch.rowValue(host: "192.168.1.146", network: Self.wifi, everyNetwork: true, stacked: false)
            == "192.168.1.146\u{00A0}· Wi-Fi")
    }

    @Test("Stacked or not, a row with no network to name is the address alone")
    func rowStackedAddressOnly() {
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: Self.usb, everyNetwork: false, stacked: true) == "10.0.0.21")
        #expect(MixerSearch.rowValue(host: "10.0.0.21", network: nil, everyNetwork: true, stacked: true) == "10.0.0.21")
    }

    @Test("The USB note says Tap on an iPhone or iPad and Click on a Mac")
    func usbChoiceNoteByPlatform() {
        #expect(MixerSearch.usbChoiceNote(platform: .iOS)
            == "More than one Mixer of this kind answered. Tap the one plugged in by USB.")
        #expect(MixerSearch.usbChoiceNote(platform: .macOS)
            == "More than one Mixer of this kind answered. Click the one plugged in by USB.")
    }

    @Test("No network: VoiceOver hears the note on screen, never \"No Mixer answered\"")
    func announcementNoNetwork() {
        #expect(MixerSearch.announcement(foundCount: 0, noNetwork: true, notes: []) == MixerSearch.noNetworkNote)
        #expect(MixerSearch.noNetworkNote == "Not on a Wi-Fi or Ethernet network.")
    }

    @Test("No network but a self-assigned one: VoiceOver hears ShowKit's note, as the screen shows it")
    func announcementNoNetworkWithNotes() {
        let note = Self.selfAssigned.noUsableAddressNote
        #expect(MixerSearch.announcement(foundCount: 0, noNetwork: true, notes: [note]) == note)
    }

    @Test("A network searched with notes beside it: the count is still announced")
    func announcementNetworkWithNotes() {
        #expect(MixerSearch.announcement(foundCount: 0, noNetwork: false, notes: ["x"]) == "No Mixer answered")
        #expect(MixerSearch.announcement(foundCount: 1, noNetwork: false, notes: ["x"]) == "1 Mixer found")
    }

    // MARK: Blocked replies (ShowKit #119)

    /// ShowKit's own note, from a search that found nothing because the system refused its reads.
    static let blockedNote = ScanReport(
        found: [], networks: [NetworkScanOutcome(interfaceName: "en0", end: .listened, readFailures: [EPERM: 3])]
    ).repliesBlockedNote

    @Test("Replies blocked: ShowKit's note replaces \"No Mixer answered.\" and its footnote")
    func emptyNoteBlocked() throws {
        let blocked = try #require(Self.blockedNote)
        let note = MixerSearch.emptyNote(repliesBlockedNote: blocked, deviceWord: "iPhone", platform: .iOS)
        #expect(note.status == nil)
        #expect(note.footnote == blocked)
    }

    @Test("Replies not blocked: \"No Mixer answered.\" and its footnote, as before")
    func emptyNoteNotBlocked() {
        let note = MixerSearch.emptyNote(repliesBlockedNote: nil, deviceWord: "Mac", platform: .macOS)
        #expect(note.status == MixerSearch.emptyStatus)
        #expect(note.footnote == MixerSearch.emptyFootnote(deviceWord: "Mac", platform: .macOS))
    }

    @Test("Replies blocked: VoiceOver hears ShowKit's note, never \"No Mixer answered\"")
    func announcementBlocked() throws {
        let blocked = try #require(Self.blockedNote)
        #expect(MixerSearch.announcement(foundCount: 0, repliesBlockedNote: blocked) == blocked)
        #expect(MixerSearch.announcement(foundCount: 0, notes: ["x"], repliesBlockedNote: blocked) == blocked)
    }

    @Test("A desk name that holds a different model keeps the model: MR18 Studio is an XR18 here")
    func modelPartialOtherModel() {
        #expect(MixerSearch.rowTitle(networkName: "MR18 Studio", model: "XR18") == "MR18 Studio (XR18)")
    }

    @Test("A desk name that holds only part of the model keeps the model: XR1 is not XR18")
    func modelPartialPrefix() {
        #expect(MixerSearch.rowTitle(networkName: "XR1", model: "XR18") == "XR1 (XR18)")
        #expect(MixerSearch.accessibilityLabel(networkName: "XR1", model: "XR18", host: "10.0.0.21", network: nil, everyNetwork: false)
            == "XR1, XR18, at 10.0.0.21")
    }
}
