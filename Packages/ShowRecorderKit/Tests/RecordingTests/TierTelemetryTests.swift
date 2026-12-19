import Foundation
import Telemetry
import Testing

@testable import Recording

/// The telemetry tier on the clock (#1413): when the Trial's end passes while the app runs, the new tier is sent then,
/// without waiting for the App Store. Nothing more is sent while nothing changes.
@MainActor
@Suite("Tier telemetry")
struct TierTelemetryTests {
    nonisolated static let started = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static func day(_ n: Double) -> Date { started.addingTimeInterval(n * 86_400) }

    nonisolated static let trial = OwnedPurchase(productID: ProPurchases.trialProductID, purchaseDate: started)
    nonisolated static let pro = OwnedPurchase(productID: ProPurchases.proProductID, purchaseDate: day(-20))

    /// A device clock the test moves: a wait moves it on by what was asked, as if that time had passed.
    final class DeviceClock {
        var now: Date
        var waits: [Duration] = []
        init(_ now: Date) { self.now = now }
        func sleep(_ duration: Duration) {
            waits.append(duration)
            now = now.addingTimeInterval(Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
        }
    }

    /// What the App Store last said is owned; the test changes it as the App Store would answer.
    final class Store {
        var owned: [OwnedPurchase]?
        var signed: Date?
        init(_ owned: [OwnedPurchase]?) { self.owned = owned }
        func licensing(at clock: Date) -> Licensing {
            Licensing(
                status: ProStatus(lastKnown: owned.map(ProPurchases.init(owned:))), signedClock: SignedClock(newest: signed),
                proOffered: true, readyFamily: nil, build: BuildEnvironment(isDebugBuild: false, distribution: .production),
                clock: clock)
        }
    }

    /// The tier telemetry for `store` on `clock`, and what it sent.
    func watch(_ store: Store, _ clock: DeviceClock) -> (TierTelemetry, () -> [TelemetryTier?]) {
        var sent: [TelemetryTier?] = []
        let telemetry = TierTelemetry(
            licensing: { store.licensing(at: $0) }, now: { clock.now }, sleep: { clock.sleep($0) }, send: { sent.append($0) })
        return (telemetry, { sent })
    }

    @Test("A Trial that runs out while the app runs is sent as Free at its end, not left as trial (#1413)")
    func trialRunsOutOnTheClock() async {
        let clock = DeviceClock(Self.day(13.5))
        let (telemetry, sent) = watch(Store([Self.trial]), clock)
        telemetry.refresh()
        #expect(sent() == [.trial])
        await telemetry.waiting?.value
        #expect(clock.waits == [.seconds(43_200)], "it waits for the Trial's end, half a day away")
        #expect(clock.now == Self.day(14))
        #expect(sent() == [.trial, .free])
        #expect(telemetry.waiting == nil, "on Free there is nothing more to wait for")
    }

    @Test("From the Trial's first day, the wait is for its end, fourteen days on")
    func waitsForTheTrialsEnd() async {
        let clock = DeviceClock(Self.day(0))
        let (telemetry, sent) = watch(Store([Self.trial]), clock)
        telemetry.refresh()
        await telemetry.waiting?.value
        #expect(clock.waits == [.seconds(14 * 86_400)])
        #expect(sent() == [.trial, .free])
    }

    @Test("A clock set back behind the newest signed date waits only until the Trial's end, by the device clock (#936)")
    func signedClockLaterThanTheDevice() async {
        let store = Store([Self.trial])
        store.signed = Self.day(10)
        let clock = DeviceClock(Self.day(5))
        let (telemetry, sent) = watch(store, clock)
        telemetry.refresh()
        await telemetry.waiting?.value
        #expect(sent() == [.trial, .free])
        #expect(clock.now == Self.day(14))
    }

    @Test("Nothing more is sent while nothing changes")
    func noExtraTierEvents() {
        let clock = DeviceClock(Self.day(3))
        let (telemetry, sent) = watch(Store([Self.trial]), clock)
        telemetry.refresh()
        telemetry.refresh()
        telemetry.refresh()
        #expect(sent() == [.trial])
    }

    @Test("Free, Pro and a plan not known yet are sent once and never waited on", arguments: [
        ([OwnedPurchase]?.none, TelemetryTier?.none),
        ([], .free),
        ([pro], .pro),
        ([pro, trial], .pro),
    ])
    func nothingToWaitFor(owned: [OwnedPurchase]?, tier: TelemetryTier?) {
        let clock = DeviceClock(Self.day(3))
        let (telemetry, sent) = watch(Store(owned), clock)
        telemetry.refresh()
        #expect(sent() == [tier])
        #expect(telemetry.waiting == nil)
        #expect(clock.waits.isEmpty)
    }

    @Test("A Trial that ended while the app was closed is right at the next launch, as today")
    func endedWhileClosed() {
        let clock = DeviceClock(Self.day(15))
        let (telemetry, sent) = watch(Store([Self.trial]), clock)
        telemetry.refresh()
        #expect(sent() == [.free])
        #expect(telemetry.waiting == nil)
    }

    @Test("Pro bought during the Trial is sent when the App Store answers, and the wait for the Trial's end stops")
    func proBoughtDuringTheTrial() {
        let clock = DeviceClock(Self.day(3))
        let store = Store([Self.trial])
        let (telemetry, sent) = watch(store, clock)
        telemetry.refresh()
        store.owned = [Self.trial, Self.pro]
        telemetry.refresh()
        #expect(sent() == [.trial, .pro])
        #expect(telemetry.waiting == nil)
    }
}
