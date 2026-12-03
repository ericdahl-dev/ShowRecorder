import Foundation
import MixerLink
@testable import Recording
import Telemetry
import Testing

/// The License module's table (#1322): every plan, by Ready family, by build environment, by whether Pro is offered,
/// for every question. The expected answers are today's, read from `ProStore`, `RecordScreenModel` and the sheets.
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

        var testDescription: String { name }

        func limits(on ready: MixerFamily?) -> Bool {
            if let packFamily, packFamily == ready { return false }
            return limited
        }
    }

    static let plans: [Plan] = [
        Plan(name: "unknown: the App Store has never answered", owned: nil, asOwned: nil, title: "Checking with the App Store…", limited: false),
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
        Plan(
            name: "X Air pack owner (#969)", owned: [xAirPack], asOwned: .free, title: "X Air pack", limited: true, packFamily: .xAir,
            sheetOfferWithPacks: .upgrade, telemetry: .free),
        // #889: the pack owner still sees their Trial, on the sheets, the chip and in Settings.
        Plan(
            name: "X Air pack owner in the Trial (#889)", owned: [xAirPack, trial], asOwned: .trial(daysLeft: 14),
            title: "14-day Trial, 14 days left", limited: false, packFamily: .xAir, trialStarted: true,
            chipText: "14-day Trial, 14 days left", sheetOfferWithPacks: .upgrade, telemetry: .trial),
        // #961: a pack on the Ready family doesn't hide the Trial's last days.
        Plan(
            name: "X Air pack owner in the Trial's last days (#961)", owned: [xAirPack, trial], clock: day(12.5),
            asOwned: .trial(daysLeft: 2), title: "14-day Trial, 2 days left", limited: false, packFamily: .xAir, trialStarted: true,
            chipText: "14-day Trial, 2 days left", sheetOfferWithPacks: .upgrade, telemetry: .trial, noteDaysLeft: 2),
        Plan(
            name: "X32 pack shared by the family", owned: [sharedX32Pack], asOwned: .free, title: "X32 pack", limited: true,
            packFamily: .x32, telemetry: .free),
        Plan(name: "Pro", owned: [pro], asOwned: .pro, title: "Pro", limited: false, telemetry: .pro),
        Plan(
            name: "Pro during the Trial", owned: [pro, trial], asOwned: .pro, title: "Pro", limited: false, trialStarted: true,
            telemetry: .pro),
        Plan(
            name: "Pro by the upgrade on an X Air pack", owned: [xAirPack, upgrade], asOwned: .pro, title: "Pro", limited: false,
            packFamily: .xAir, telemetry: .pro),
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

    @Test("offerDue, the 14-day Trial on its own: a Free record press before any Trial", arguments: rows)
    func trialOfferDue(row: Row) {
        // Today's caller asks the record-press License, so a pack owner with their mixer Ready isn't offered the Trial
        // here, though Settings (the plan as owned) still shows them Start 14-day Trial. An open question in #1322.
        let due: Licensing.Offer? = row.limits && !row.plan.trialStarted ? .trial : nil
        #expect(row.due(.launch(alreadyOffered: false, recording: false, proPrice: "$4.99", anotherSheetOpen: false)) == due)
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

    @Test("offerDue, when a Show ends: the first-Show offer from the plan as owned (#969)", arguments: rows)
    func offerDueWhenAShowEnds(row: Row) {
        #expect(row.due(.showEnded(show: "Friday", takeCount: 3)) == (row.offersPro ? .pro(.firstShowEnded) : nil))
        #expect(row.due(.showEnded(show: "Friday", takeCount: 0)) == nil, "a Show with no Take offers nothing")
    }

    @Test("offerDue keeps what was offered: the Trial note and the first-Show offer come once")
    func offersComeOnce() {
        let row = Row(plan: Self.plans.first { $0.name.contains("#961") }!, ready: .xAir, build: Self.builds[0], proOffered: true)
        var offers = ProOffers(defaults: UserDefaults(suiteName: "LicensingTests-\(UUID().uuidString)")!)
        let stopped = Licensing.Occasion.takeStopped(show: "Friday", isRecording: false, driveConnected: true, mixerNamed: true)
        #expect(row.licensing.offerDue(stopped, offers: &offers) == .pro(.trialEndingSoon(daysLeft: 2)))
        #expect(row.licensing.offerDue(stopped, offers: &offers) == nil)
        #expect(row.licensing.offerDue(.showEnded(show: "Saturday", takeCount: 1), offers: &offers) == .pro(.firstShowEnded))
        #expect(row.licensing.offerDue(.showEnded(show: "Sunday", takeCount: 1), offers: &offers) == nil)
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
        #expect(BuildEnvironment(isDebugBuild: true, distribution: nil).isDebugBuild)
        #expect(BuildEnvironment(isDebugBuild: false, distribution: .sandbox) != BuildEnvironment(isDebugBuild: false, distribution: .production))
    }
}
