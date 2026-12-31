import Foundation
import MixerLink
import Telemetry

/// The build the app is running as: Debug or Release, and where StoreKit says a Release build came from. Features that
/// ship hidden (`AvailabilityLevel`) are judged from it.
public struct BuildEnvironment: Equatable, Sendable {
    public var isDebugBuild: Bool
    /// Nil until StoreKit has answered (`DemoSignalAvailability.resolveEnvironment()`).
    public var distribution: DistributionEnvironment?

    public init(isDebugBuild: Bool, distribution: DistributionEnvironment?) {
        self.isDebugBuild = isDebugBuild
        self.distribution = distribution
    }

    /// The running app's build: Debug or Release, and what StoreKit has said so far about where it came from.
    public static var current: BuildEnvironment {
        #if DEBUG
        BuildEnvironment(isDebugBuild: true, distribution: DemoSignalAvailability.environment)
        #else
        BuildEnvironment(isDebugBuild: false, distribution: DemoSignalAvailability.environment)
        #endif
    }
}

/// The plan as owned, whatever is Ready: what Settings and the Trial sheets show (#889).
public struct OwnedPlan: Equatable, Sendable {
    /// Free, Trial or Pro as owned; nil while the App Store hasn't said what's owned. A mixer pack alone is Free here.
    public var tier: Tier?
    /// How Settings names the plan: a pack owner's is their pack, unless Pro is owned or a Trial is running.
    public var title: String
    /// Whether a 14-day Trial was ever started on this Apple Account, running or not.
    public var trialStarted: Bool
    /// When the Trial ends or ended; nil before any Trial.
    public var trialEnds: Date?
    /// The record screen's quiet days-left chip during a Trial; nothing otherwise.
    public var chip: PowerStatus.Chip?
    /// What the Trial sheets offer: the upgrade to someone who bought a pack, where packs are offered; else Pro (#962).
    public var sheetOffer: PackOffer.Item
    /// The Settings footer for someone on Free who owns a mixer pack, where packs are offered (#705); nil otherwise. During a
    /// Trial the Plan row says Trial, so the footer says what Free keeps instead.
    public var packFooter: String?
}

/// The License module (#1322): every limit, offer and Pro question, asked by intent. A pure value built from what the
/// App Store last said (the purchases and the newest signed date), whether Pro is offered, the Ready family, the build
/// environment and the device clock.
///
/// Two readings of the same purchases live in here, and each question picks its own, so a caller can't pick the wrong
/// one (#889, #961, #969): the record press, where the Ready family's mixer pack counts as Pro, and the plan as owned,
/// where it doesn't.
public struct Licensing: Equatable, Sendable {
    /// A Pro feature a record press would judge.
    public enum Feature: CaseIterable, Sendable {
        case templates
        case playback
        case drive
        case autoGain
        /// Opening the input above 48 kHz (#195).
        case rateAbove48k
        /// Typed channel names on the files (#705).
        case typedNames
        /// Writing the Show report and the Reaper project for a Show changed now (#438).
        case showExtras
        /// Arming and not arming single USB Channels (#991).
        case channelArming
        /// Letting other apps play while recording (#1486).
        case otherAppsPlay
    }

    /// A moment an offer may come due.
    public enum Occasion: Equatable, Sendable {
        /// The app is up and no sheet is open: the 14-day Trial may be offered on its own, once.
        case launch(alreadyOffered: Bool, recording: Bool, proPrice: String?, anotherSheetOpen: Bool)
        /// A Take has stopped. `show` is the open Show, if any.
        case takeStopped(show: String?, isRecording: Bool, driveConnected: Bool, mixerNamed: Bool)
        /// A Show has ended with `takeCount` Takes.
        case showEnded(show: String, takeCount: Int)
    }

    /// What is due: the 14-day Trial offer, or the paywall for a moment.
    public enum Offer: Equatable, Sendable {
        case trial
        case pro(ProOfferMoment)
    }

    private let status: ProStatus
    private let signedClock: SignedClock
    private let proOffered: Bool
    private let readyFamily: MixerFamily?
    private let build: BuildEnvironment
    private let clock: Date

    /// - Parameters:
    ///   - status: what the App Store last said is owned.
    ///   - signedClock: the newest date the App Store has signed; it beats `clock` when later (#936).
    ///   - readyFamily: the Ready input's Mixer family for the license; nil for any other input, or with nothing Ready.
    ///   - clock: the device clock.
    public init(status: ProStatus, signedClock: SignedClock, proOffered: Bool, readyFamily: MixerFamily?, build: BuildEnvironment, clock: Date) {
        self.status = status
        self.signedClock = signedClock
        self.proOffered = proOffered
        self.readyFamily = readyFamily
        self.build = build
        self.clock = clock
    }

    /// The date everything is judged at: the device clock, or the newest signed date if that is later (#936).
    private var now: Date { signedClock.now(clock: clock) }
    /// The record press: the Ready family's mixer pack counts as Pro (#705).
    private var recordPress: License { status.license(proOffered: proOffered, readyFamily: readyFamily, now: now) }
    /// The plan as owned, whatever is Ready: a pack alone is Free, and a running Trial isn't hidden by one.
    private var asOwned: License { status.license(proOffered: proOffered, now: now) }

    /// What a Take pressed now gets, with the Ready family's pack counting as Pro; nil (nothing limited) while Pro isn't
    /// offered or the App Store hasn't said what's owned. Frozen into the Take at the record press (Show-Safe Promise).
    public func takeGets(channelCount: Int, notArmed: Set<Int> = []) -> TakeAllowance? {
        recordPress.allowance(channelCount: channelCount, notArmed: notArmed)
    }

    /// What Settings and the Trial sheets show: the plan as owned, so a pack on the Ready family doesn't hide a Trial (#889).
    public var ownedPlan: OwnedPlan {
        let license = asOwned, purchases = status.purchases
        let items = PackOffer.items(
            ownsPro: purchases.ownsPro, readyFamily: nil, ownedPacks: purchases.ownedPacks, boughtPacks: purchases.boughtPacks,
            packsOffered: packsOffered)
        return OwnedPlan(
            tier: license.tier,
            title: PackOffer.planTitle(tier: license.tier, ownsPro: purchases.ownsPro, ownedPacks: purchases.ownedPacks),
            trialStarted: license.trialStarted,
            trialEnds: purchases.trialStartedAt.map(Entitlement.trialEnd(startedAt:)),
            chip: license.chip,
            sheetOffer: items.contains(.upgrade) ? .upgrade : .pro,
            packFooter: proOffered && packsOffered && license.tier == .free
                ? PackOffer.ownerFooter(ownedPacks: purchases.ownedPacks, boughtPacks: purchases.boughtPacks) : nil)
    }

    /// Whether a Pro feature may be used now, as a record press would judge it: the Ready family's pack counts as Pro.
    /// Only the license half of the answer: "never during a Take" stays with whoever knows a Take is running.
    public func canUse(_ feature: Feature) -> Bool {
        let license = recordPress
        switch feature {
        case .templates: return license.templateAccess(isRecording: false) == .usable
        case .playback: return license.playbackAccess(takeBusy: false) == .usable
        case .drive: return license.allowsDrive
        case .autoGain: return license.allowsAutoGain
        case .rateAbove48k: return !license.capsAt48k
        case .typedNames, .channelArming, .otherAppsPlay: return !license.limits
        case .showExtras: return license.allowsProExtras
        }
    }

    /// Whether Templates can be used now: `canUse(.templates)` with the Take half the caller knows.
    public func templateAccess(isRecording: Bool) -> TemplateAccess {
        recordPress.templateAccess(isRecording: isRecording)
    }

    /// Whether a Take can be played back now (#1257): `canUse(.playback)` with the Take half the caller knows.
    public func playbackAccess(takeBusy: Bool) -> PlaybackAccess {
        recordPress.playbackAccess(takeBusy: takeBusy)
    }

    /// How many of `channelCount` USB Channels a Take pressed now records, with `notArmed` chosen: all of them on Free (#991).
    public func recordedChannelCount(channelCount: Int, notArmed: Set<Int>) -> Int {
        recordPress.recordedChannelCount(channelCount: channelCount, notArmed: notArmed)
    }

    /// The USB Channels (from 1) a lane shows as not armed: during a Take the ones it was started without, between Takes the
    /// ones a press now would leave out.
    public func notArmedLanes(chosen: Set<Int>, channelCount: Int, takeAllowance: TakeAllowance?, isRecording: Bool) -> Set<Int> {
        ChannelArming.notArmedLanes(
            chosen: chosen, license: recordPress, channelCount: channelCount, takeAllowance: takeAllowance, isRecording: isRecording)
    }

    /// What the paywall and Settings list to buy (#705): the Ready family's pack first with Pro beside it, Pro alone, or only
    /// the upgrade for someone who bought a pack. Nothing once Pro is owned, while Pro isn't offered, or while the App Store
    /// hasn't said what's owned, the same in both places.
    public var purchasable: [PackOffer.Item] {
        guard proOffered, asOwned.tier != nil else { return [] }
        let purchases = status.purchases
        return PackOffer.items(
            ownsPro: purchases.ownsPro, readyFamily: readyFamily, ownedPacks: purchases.ownedPacks, boughtPacks: purchases.boughtPacks,
            packsOffered: packsOffered)
    }

    /// Whether mixer packs are offered in this build (`PackAvailability`).
    private var packsOffered: Bool {
        PackAvailability.level.isOn(isDebugBuild: build.isDebugBuild, environment: build.distribution)
    }

    /// The offer that is due on `occasion`, if any. `offers` remembers what was offered, so each comes as often as
    /// `ProOffers` allows. The Drive and generic-names moments are judged as the record press is; the Trial on its own
    /// (#1411, the same answer as Settings), the Trial's last-days note (#961) and the first-Show offer (#969) from the plan
    /// as owned. The first-Show offer never comes while the Trial runs (#1412).
    public func offerDue(_ occasion: Occasion, offers: inout ProOffers) -> Offer? {
        switch occasion {
        case .launch(let alreadyOffered, let recording, let proPrice, let anotherSheetOpen):
            let due = asOwned.offersTrial(
                alreadyOffered: alreadyOffered, recording: recording, proPrice: proPrice, anotherSheetOpen: anotherSheetOpen)
            return due ? .trial : nil
        case .takeStopped(let show, let isRecording, let driveConnected, let mixerNamed):
            let license = recordPress
            let onDevice = show.flatMap {
                offers.afterTakeOnDevice(show: $0, license: license, isRecording: isRecording, driveConnected: driveConnected)
            }
            let moment = onDevice
                ?? show.flatMap { offers.afterTakeStopped(show: $0, license: license, isRecording: isRecording, mixerNamed: mixerNamed) }
                ?? offers.betweenTakes(show: show, license: asOwned, isRecording: isRecording)
            return moment.map(Offer.pro)
        case .showEnded(let show, let takeCount):
            // Never while the Trial runs (#1412): it comes after the Trial ends. Asked before `offers`, so a Show ended
            // during the Trial doesn't use up the once-ever offer.
            let license = asOwned
            if case .trial = license.tier { return nil }
            return offers.afterShowEnded(show: show, takeCount: takeCount, license: license).map(Offer.pro)
        }
    }

    /// The plan as owned, for usage events and as a tag on crashes and failures (ADR 0007); nil until the App Store has answered.
    public var telemetryTier: TelemetryTier? {
        switch asOwned.tier {
        case .free: .free
        case .trial: .trial
        case .pro: .pro
        case nil: nil
        }
    }
}
