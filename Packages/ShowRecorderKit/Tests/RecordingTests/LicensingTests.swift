import Foundation
import MixerLink
@testable import Recording
import Telemetry
import Testing

/// The License module's table (#1322): every plan, by Ready family, by build environment, by whether Pro is offered,
/// for every question. The expected answers are today's, read from `ProStore`, `RecordScreenModel` and the sheets. The
/// cases of the per-bug app tests it replaced (FirstShowOfferTests, TrialNoteTests, TrialSheetTests) are its rows:
/// #889, #961, #962, #969 and #972.
@Suite("Licensing")
struct LicensingTests {
    static let started = Date(timeIntervalSince1970: 1_800_000_000)
    static func day(_ n: Double) -> Date { started.addingTimeInterval(n * 86_400) }

    static let trial = OwnedPurchase(productID: ProPurchases.trialProductID, purchaseDate: started)
    static let pro = OwnedPurchase(productID: ProPurchases.proProductID, purchaseDate: day(-20))
    static let xAirPack = OwnedPurchase(productID: ProPurchases.packProductIDs[.xAir]!, purchaseDate: day(-20))
    static let sharedX32Pack = OwnedPurchase(productID: ProPurchases.packProductIDs[.x32]!, purchaseDate: day(-20), isFamilyShared: true)
    static let upgrade = OwnedPurchase(productID: ProPurchases.upgradeProductID, purchaseDate: day(-10))

    /// One plan: what the App Store last said, the clocks, and the answers that follow, written out by hand.
    struct Plan: Sendable, CustomTestStringConvertible {
        var name: String
        /// What the App Store last said is owned; nil before it has ever answered.
        var owned: [OwnedPurchase]?
        /// The device clock, and the newest date the App Store has signed.
        var clock = LicensingTests.day(0.5)
        var signed: Date?
        /// The plan as owned, whatever is Ready.
        var asOwned: Tier?
        var title: String
        /// A record press is limited (Free) on every input, except `packFamily`'s where a pack is owned.
        var limited: Bool
        var packFamily: MixerFamily?
        var trialStarted = false
        var chipText: String?
        /// What the Trial sheets offer in a build that offers mixer packs; a build without them offers Pro.
        var sheetOfferWithPacks = PackOffer.Item.pro
        var telemetry: TelemetryTier?
        /// The Trial's last days, when the plan as owned gets the note.
        var noteDaysLeft: Int?
        /// What the paywall and Settings list in a build that offers mixer packs; a build without them lists Pro, or
        /// nothing once Pro is owned.
        var buysWithPacks = Buys.readyPackAndPro
        /// The Settings footer for a pack owner on Free, in a build that offers mixer packs.
        var packFooter: String?

        var testDescription: String { name }

        func limits(on ready: MixerFamily?) -> Bool {
            if let packFamily, packFamily == ready { return false }
            return limited
        }
    }

    /// What there is to buy, by hand.
    enum Buys: Sendable {
        case nothing
        case pro
        case upgrade
        /// The Ready family's pack with Pro beside it; Pro alone with no family Ready.
        case readyPackAndPro
    }

    static let plans: [Plan] = [
        Plan(
            name: "unknown: the App Store has never answered", owned: nil, asOwned: nil, title: "Checking with the App Store…", limited: false,
            buysWithPacks: .nothing),
        Plan(name: "Free", owned: [], asOwned: .free, title: "Free", limited: true, telemetry: .free),
        Plan(
            name: "Trial, first day", owned: [trial], asOwned: .trial(daysLeft: 14), title: "14-day Trial, 14 days left", limited: false,
            trialStarted: true, chipText: "14-day Trial, 14 days left", telemetry: .trial),
        Plan(
            name: "Trial, last days", owned: [trial], clock: day(12.5), asOwned: .trial(daysLeft: 2), title: "14-day Trial, 2 days left",
            limited: false, trialStarted: true, chipText: "14-day Trial, 2 days left", telemetry: .trial, noteDaysLeft: 2),
        Plan(
            name: "Trial ended", owned: [trial], clock: day(15), asOwned: .free, title: "Free", limited: true, trialStarted: true,
            telemetry: .free),
        // #936: the device clock says day 5, but the App Store signed a date on day 20, so the Trial has ended.
        Plan(
            name: "Trial, clock set back behind the newest signed date (#936)", owned: [trial], clock: day(5), signed: day(20),
            asOwned: .free, title: "Free", limited: true, trialStarted: true, telemetry: .free),
        // The other way round: an older signed date never holds the clock back.
        Plan(
            name: "Trial, last days, an older signed date", owned: [trial], clock: day(12.5), signed: day(3), asOwned: .trial(daysLeft: 2),
            title: "14-day Trial, 2 days left", limited: false, trialStarted: true, chipText: "14-day Trial, 2 days left", telemetry: .trial,
            noteDaysLeft: 2),
        // #969: with the pack's mixer Ready a record press is Pro, but the plan as owned is Free, so offers still come.
        // Before any Trial the Trial sheet names the upgrade (#972), and the paywall lists it (`purchasable`).
        Plan(
            name: "X Air pack owner (#969)", owned: [xAirPack], asOwned: .free, title: "X Air pack", limited: true, packFamily: .xAir,
            sheetOfferWithPacks: .upgrade, telemetry: .free, buysWithPacks: .upgrade,
            packFooter: "Your X Air pack is Pro while an XR18 or MR18 is the audio interface. Upgrade to Pro for every one."),
        // #889: the pack owner still sees their Trial, on the sheets, the chip and in Settings.
        Plan(
            name: "X Air pack owner in the Trial (#889)", owned: [xAirPack, trial], asOwned: .trial(daysLeft: 14),
            title: "14-day Trial, 14 days left", limited: false, packFamily: .xAir, trialStarted: true,
            chipText: "14-day Trial, 14 days left", sheetOfferWithPacks: .upgrade, telemetry: .trial, buysWithPacks: .upgrade),
        // #961: a pack on the Ready family doesn't hide the Trial's last days.
        Plan(
            name: "X Air pack owner in the Trial's last days (#961)", owned: [xAirPack, trial], clock: day(12.5),
            asOwned: .trial(daysLeft: 2), title: "14-day Trial, 2 days left", limited: false, packFamily: .xAir, trialStarted: true,
            chipText: "14-day Trial, 2 days left", sheetOfferWithPacks: .upgrade, telemetry: .trial, noteDaysLeft: 2,
            buysWithPacks: .upgrade),
        Plan(
            name: "X32 pack shared by the family", owned: [sharedX32Pack], asOwned: .free, title: "X32 pack", limited: true,
            packFamily: .x32, telemetry: .free, buysWithPacks: .pro,
            packFooter: "Your X32 pack is Pro while an X32 or M32 is the audio interface. Pro covers every one."),
        // #962: a pack shared through Family Sharing doesn't earn the upgrade, so the Trial sheets offer full Pro.
        Plan(
            name: "X32 pack shared by the family, in the Trial (#962)", owned: [sharedX32Pack, trial], asOwned: .trial(daysLeft: 14),
            title: "14-day Trial, 14 days left", limited: false, packFamily: .x32, trialStarted: true,
            chipText: "14-day Trial, 14 days left", telemetry: .trial, buysWithPacks: .pro),
        Plan(name: "Pro", owned: [pro], asOwned: .pro, title: "Pro", limited: false, telemetry: .pro, buysWithPacks: .nothing),
        Plan(
            name: "Pro during the Trial", owned: [pro, trial], asOwned: .pro, title: "Pro", limited: false, trialStarted: true,
            telemetry: .pro, buysWithPacks: .nothing),
        // From TrialNoteTests: Pro bought during the Trial's last days never gets the Trial's note.
        Plan(
            name: "Pro during the Trial's last days", owned: [pro, trial], clock: day(12.5), asOwned: .pro, title: "Pro", limited: false,
            trialStarted: true, telemetry: .pro, buysWithPacks: .nothing),
        Plan(
            name: "Pro by the upgrade on an X Air pack", owned: [xAirPack, upgrade], asOwned: .pro, title: "Pro", limited: false,
            packFamily: .xAir, telemetry: .pro, buysWithPacks: .nothing),
    ]

    struct Build: Sendable, CustomTestStringConvertible {
        var name: String
        var environment: BuildEnvironment
        var testDescription: String { name }
    }

    static let builds = [
        Build(name: "Debug", environment: BuildEnvironment(isDebugBuild: true, distribution: .unknown)),
        Build(name: "Release, before StoreKit says where it came from", environment: BuildEnvironment(isDebugBuild: false, distribution: nil)),
        Build(name: "TestFlight", environment: BuildEnvironment(isDebugBuild: false, distribution: .sandbox)),
        Build(name: "App Store", environment: BuildEnvironment(isDebugBuild: false, distribution: .production)),
    ]

    /// One row of the table.
    struct Row: Sendable, CustomTestStringConvertible {
        var plan: Plan
        var ready: MixerFamily?
        var build: Build
        var proOffered: Bool

        var testDescription: String {
            let input = ready.map { "\($0.name) Ready" } ?? "no family Ready"
            return "\(plan.name) · \(input) · \(build.name) · Pro \(proOffered ? "offered" : "not offered")"
        }

        var licensing: Licensing {
            Licensing(
                status: ProStatus(lastKnown: plan.owned.map(ProPurchases.init(owned:))), signedClock: SignedClock(newest: plan.signed),
                proOffered: proOffered, readyFamily: ready, build: build.environment, clock: plan.clock)
        }

        /// Whether a record press now is limited: Free on this input, once Pro is offered.
        var limits: Bool { proOffered && plan.limits(on: ready) }
        /// Whether the plan as owned may be offered Pro at all: known, and not Pro.
        var offersPro: Bool { proOffered && plan.asOwned != nil && plan.asOwned != .pro }
        /// The Trial's last-days note, from the plan as owned.
        var note: Licensing.Offer? {
            guard proOffered, let days = plan.noteDaysLeft else { return nil }
            return .pro(.trialEndingSoon(daysLeft: days))
        }

        func due(_ occasion: Licensing.Occasion) -> Licensing.Offer? {
            var offers = ProOffers(defaults: UserDefaults(suiteName: "LicensingTests-\(UUID().uuidString)")!)
            return licensing.offerDue(occasion, offers: &offers)
        }
    }

    static let rows: [Row] = plans.flatMap { plan in
        [MixerFamily?.none, .xAir, .x32].flatMap { ready in
            builds.flatMap { build in [true, false].map { Row(plan: plan, ready: ready, build: build, proOffered: $0) } }
        }
    }

    static let everyChannel = TakeAllowance(recordedChannels: [1, 3, 4], showReport: true, reaperExport: true, namingByHand: true)
    static let freeTake = TakeAllowance(
        recordedChannels: [1, 2, 3, 4], showReport: false, reaperExport: false, namingByHand: false, driveCopy: false, markerLimit: 3,
        mixerLinkNames: false, autoGain: false, clipProtection: false)

    @Test("takeGets: what a Take pressed now gets, with the Ready family's pack counting as Pro", arguments: rows)
    func takeGets(row: Row) {
        let licensing = row.licensing
        let armed = licensing.takeGets(channelCount: 4)
        let withOneNotArmed = licensing.takeGets(channelCount: 4, notArmed: [2])
        if !row.proOffered {
            // Nothing is limited, and a channel that isn't armed still gets no Stem.
            #expect(armed == nil)
            #expect(withOneNotArmed == Self.everyChannel)
        } else if row.plan.asOwned == nil {
            #expect(armed == nil)
            #expect(withOneNotArmed == nil)
        } else if row.limits {
            // Free records every USB Channel, whatever is armed.
            #expect(armed == Self.freeTake)
            #expect(withOneNotArmed == Self.freeTake)
        } else {
            #expect(armed?.recordedChannels == [1, 2, 3, 4])
            #expect(withOneNotArmed == Self.everyChannel)
        }
    }

    @Test("ownedPlan: what Settings and the sheets show, whatever is Ready", arguments: rows)
    func ownedPlan(row: Row) {
        let plan = row.licensing.ownedPlan
        #expect(plan.tier == row.plan.asOwned)
        #expect(plan.title == row.plan.title)
        #expect(plan.trialStarted == row.plan.trialStarted)
        #expect(plan.trialEnds == (row.plan.trialStarted ? Self.day(14) : nil))
        #expect(plan.chip?.text == (row.proOffered ? row.plan.chipText : nil))
        #expect(plan.chip.map { $0.id == Tier.chipID } ?? true)
        let packsOffered = PackAvailability.level.isOn(
            isDebugBuild: row.build.environment.isDebugBuild, environment: row.build.environment.distribution)
        #expect(plan.sheetOffer == (packsOffered ? row.plan.sheetOfferWithPacks : .pro))
    }

    @Test("canUse: Templates, playback, the Drive, auto-gain and rates above 48 kHz, as a record press would judge", arguments: rows)
    func canUse(row: Row) {
        let licensing = row.licensing
        for feature in Licensing.Feature.allCases {
            #expect(licensing.canUse(feature) == !row.limits, "\(feature)")
        }
    }

    @Test("canUse, the license half of Templates and playback: never during a Take, and Pro only on a limited press", arguments: rows)
    func accessDuringAndBetweenTakes(row: Row) {
        let licensing = row.licensing
        #expect(licensing.templateAccess(isRecording: true) == .takeRunning)
        #expect(licensing.templateAccess(isRecording: false) == (row.limits ? .proOnly : .usable))
        #expect(licensing.playbackAccess(takeBusy: true) == .takeRunning)
        #expect(licensing.playbackAccess(takeBusy: false) == (row.limits ? .proOnly : .usable))
    }

    @Test("recordedChannelCount and notArmedLanes: what a Take pressed now records and leaves out", arguments: rows)
    func channelsAPressRecords(row: Row) {
        let licensing = row.licensing
        // A channel left out is applied by Pro and the Trial, and when Pro isn't offered; never on Free or while unknown.
        let appliesArming = !row.proOffered || (row.plan.asOwned != nil && !row.limits)
        #expect(licensing.recordedChannelCount(channelCount: 4, notArmed: [2]) == (appliesArming ? 3 : 4))
        #expect(licensing.recordedChannelCount(channelCount: 4, notArmed: []) == 4)
        #expect(licensing.notArmedLanes(chosen: [2], channelCount: 4, takeAllowance: nil, isRecording: false) == (appliesArming ? [2] : []))
        // During a Take the lanes are the running Take's, whatever the plan now.
        #expect(licensing.notArmedLanes(chosen: [2], channelCount: 4, takeAllowance: Self.everyChannel, isRecording: true) == [2])
        #expect(licensing.notArmedLanes(chosen: [2], channelCount: 4, takeAllowance: Self.freeTake, isRecording: true) == [])
        #expect(licensing.notArmedLanes(chosen: [2], channelCount: 4, takeAllowance: nil, isRecording: true) == [])
    }

    @Test("purchasable: what the paywall and Settings list, the same in both, and nothing while the plan is unknown", arguments: rows)
    func purchasable(row: Row) {
        let packsOffered = PackAvailability.level.isOn(
            isDebugBuild: row.build.environment.isDebugBuild, environment: row.build.environment.distribution)
        let buys = packsOffered || row.plan.buysWithPacks == .nothing ? row.plan.buysWithPacks : .pro
        let expected: [PackOffer.Item] = switch buys {
        case _ where !row.proOffered || row.plan.asOwned == nil: []
        case .nothing: []
        case .pro: [.pro]
        case .upgrade: [.upgrade]
        case .readyPackAndPro: row.ready.map { [.pack($0), .pro] } ?? [.pro]
        }
        #expect(row.licensing.purchasable == expected)
    }

    @Test("ownedPlan.packFooter: the Settings footer for a pack owner on Free, where packs are offered", arguments: rows)
    func packFooter(row: Row) {
        let packsOffered = PackAvailability.level.isOn(
            isDebugBuild: row.build.environment.isDebugBuild, environment: row.build.environment.distribution)
        let shown = row.proOffered && packsOffered && row.plan.asOwned == .free
        #expect(row.licensing.ownedPlan.packFooter == (shown ? row.plan.packFooter : nil))
    }

    @Test("offerDue, the 14-day Trial on its own: the plan as owned is Free and no Trial was ever started (#1411)", arguments: rows)
    func trialOfferDue(row: Row) {
        // The same answer as Settings' Start 14-day Trial (#1411): a pack owner who never started the Trial is offered it at
        // launch whichever family is Ready, their pack's included.
        let due: Licensing.Offer? = row.proOffered && row.plan.asOwned == .free && !row.plan.trialStarted ? .trial : nil
        #expect(row.due(.launch(alreadyOffered: false, recording: false, proPrice: "$4.99", anotherSheetOpen: false)) == due)
        let plan = row.licensing.ownedPlan
        let settingsOffers = row.proOffered && plan.tier == .free && !plan.trialStarted
        #expect((due == .trial) == settingsOffers, "the launch offer and Settings agree")
        #expect(row.due(.launch(alreadyOffered: true, recording: false, proPrice: "$4.99", anotherSheetOpen: false)) == nil)
        #expect(row.due(.launch(alreadyOffered: false, recording: true, proPrice: "$4.99", anotherSheetOpen: false)) == nil)
        #expect(row.due(.launch(alreadyOffered: false, recording: false, proPrice: nil, anotherSheetOpen: false)) == nil)
        #expect(row.due(.launch(alreadyOffered: false, recording: false, proPrice: "$4.99", anotherSheetOpen: true)) == nil)
    }

    @Test("offerDue, after a Take: the Drive and generic names from the record press, the Trial note from the plan as owned", arguments: rows)
    func offerDueAfterATake(row: Row) {
        func stopped(isRecording: Bool = false, driveConnected: Bool, mixerNamed: Bool, show: String? = "Friday") -> Licensing.Offer? {
            row.due(.takeStopped(show: show, isRecording: isRecording, driveConnected: driveConnected, mixerNamed: mixerNamed))
        }
        // A limited press never has a Trial running, so the note only ever follows a press that wasn't limited (#961).
        #expect(stopped(driveConnected: true, mixerNamed: true) == (row.limits ? .pro(.driveOnFree) : row.note))
        #expect(stopped(driveConnected: false, mixerNamed: true) == (row.limits ? .pro(.genericNames) : row.note))
        #expect(stopped(driveConnected: false, mixerNamed: false) == row.note)
        #expect(stopped(driveConnected: false, mixerNamed: false, show: nil) == row.note)
        #expect(stopped(driveConnected: true, mixerNamed: true, show: nil) == row.note, "with no Show open only the Trial note can come")
        #expect(stopped(isRecording: true, driveConnected: true, mixerNamed: true) == nil, "never during a Take")
    }

    @Test("offerDue, when a Show ends: the first-Show offer from the plan as owned (#969), never while the Trial runs (#1412)", arguments: rows)
    func offerDueWhenAShowEnds(row: Row) {
        // Only Free as owned gets it: not Pro, not before the App Store has answered, and not during a Trial, from its first
        // day to its last (#1412). Once the Trial has ended, by date or on the clock, it comes as it does on Free.
        let offered = row.proOffered && row.plan.asOwned == .free
        #expect(row.due(.showEnded(show: "Friday", takeCount: 3)) == (offered ? .pro(.firstShowEnded) : nil))
        #expect(row.due(.showEnded(show: "Friday", takeCount: 0)) == nil, "a Show with no Take offers nothing")
    }

    @Test("offerDue keeps what was offered: the Trial note and the first-Show offer come once, the first-Show offer after the Trial")
    func offersComeOnce() {
        let plan = Self.plans.first { $0.name.contains("#961") }!
        let row = Row(plan: plan, ready: .xAir, build: Self.builds[0], proOffered: true)
        var offers = ProOffers(defaults: UserDefaults(suiteName: "LicensingTests-\(UUID().uuidString)")!)
        let stopped = Licensing.Occasion.takeStopped(show: "Friday", isRecording: false, driveConnected: true, mixerNamed: true)
        #expect(row.licensing.offerDue(stopped, offers: &offers) == .pro(.trialEndingSoon(daysLeft: 2)))
        #expect(row.licensing.offerDue(stopped, offers: &offers) == nil)
        // Shows that end during the Trial don't use up the first-Show offer (#1412): it comes once the Trial has ended.
        #expect(row.licensing.offerDue(.showEnded(show: "Saturday", takeCount: 1), offers: &offers) == nil)
        var ended = plan
        ended.clock = Self.day(15)
        let afterTheTrial = Row(plan: ended, ready: .xAir, build: Self.builds[0], proOffered: true)
        #expect(afterTheTrial.licensing.offerDue(.showEnded(show: "Sunday", takeCount: 1), offers: &offers) == .pro(.firstShowEnded))
        #expect(afterTheTrial.licensing.offerDue(.showEnded(show: "Monday", takeCount: 1), offers: &offers) == nil)
    }

    @Test("telemetryTier: the plan as owned, whatever is Ready", arguments: rows)
    func telemetryTier(row: Row) {
        #expect(row.licensing.telemetryTier == row.plan.telemetry)
    }

    @Test("The table has every plan by every Ready family by every build, with Pro offered and not")
    func tableIsWhole() {
        #expect(Self.rows.count == Self.plans.count * 3 * Self.builds.count * 2)
    }

    @Test("The build environment for the running app's three distributions")
    func buildEnvironments() {
        #if DEBUG
        #expect(BuildEnvironment.current.isDebugBuild)
        #else
        #expect(!BuildEnvironment.current.isDebugBuild)
        #endif
        #expect(BuildEnvironment.current.distribution == DemoSignalAvailability.environment)
        #expect(BuildEnvironment(isDebugBuild: true, distribution: nil).isDebugBuild)
        #expect(BuildEnvironment(isDebugBuild: false, distribution: .sandbox) != BuildEnvironment(isDebugBuild: false, distribution: .production))
    }
}
