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

    // Not written yet (#1322): the table test comes first, and these answers are wrong on purpose.

    public func takeGets(channelCount: Int, notArmed: Set<Int> = []) -> TakeAllowance? {
        TakeAllowance(recordedChannels: [], showReport: false, reaperExport: false, namingByHand: false)
    }

    public var ownedPlan: OwnedPlan {
        OwnedPlan(tier: nil, title: "", trialStarted: !status.tierKnown, trialEnds: nil, chip: nil, sheetOffer: .pack(.xAir))
    }

    public func canUse(_ feature: Feature) -> Bool {
        false
    }

    public func offerDue(_ occasion: Occasion, offers: inout ProOffers) -> Offer? {
        .pro(.genericNames)
    }

    public var telemetryTier: TelemetryTier? {
        proOffered ? .pro : .free
    }
}
