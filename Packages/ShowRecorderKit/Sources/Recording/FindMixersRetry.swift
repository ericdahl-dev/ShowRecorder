import Foundation

/// Whether the app is at the front, as Find Mixers sees it (#1470). The app passes its scene phase in; a system alert,
/// such as the Local Network prompt, takes the scene to inactive, not to the background, so anything but active counts
/// as away.
@MainActor
public final class FindMixersFront {
    public private(set) var isFront: Bool
    /// Whether the app was away at any time since the last `beginSearch()`.
    private(set) var wasAwaySinceSearchBegan = false
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    public init(isFront: Bool = true) {
        self.isFront = isFront
    }

    /// The scene phase changed: `isFront` is true for active.
    public func update(isFront: Bool) {
        self.isFront = isFront
        if !isFront { wasAwaySinceSearchBegan = true }
        if isFront {
            let resumed = waiting
            waiting = []
            for continuation in resumed { continuation.resume(returning: true) }
        }
    }

    /// A search starts: away counts from now. Already away (the search began behind an alert) counts too.
    func beginSearch() {
        wasAwaySinceSearchBegan = !isFront
    }

    /// How many searches are waiting for the front.
    var waitingCount: Int { waiting.count }

    /// Releases any search waiting for the front, so it ends without its retry. Find Mixers calls it when it leaves the
    /// screen, so a search left waiting while the app was away never stays waiting.
    public func cancelWaiting() {
        let released = waiting
        waiting = []
        for continuation in released { continuation.resume(returning: false) }
    }

    /// Returns true once the app is at the front (at once if it is), or false if `cancelWaiting()` released it first.
    func untilFront() async -> Bool {
        guard !isFront else { return true }
        return await withCheckedContinuation { waiting.append($0) }
    }
}

/// Find Mixers' one automatic retry (#1470). On iOS the first local-network send asks for Local Network access, and
/// the replies are lost while the prompt is up, so a fresh install's first search finds nothing. iOS offers no way to
/// read whether access was granted, so an empty search retries once, a short pause later, when the prompt was likely
/// just shown:
///
/// - the first search of this install (an install updated from a version without this rule counts as fresh once), or
/// - the app left the front during the search (the prompt, like any system alert, makes the app inactive).
///
/// The retry waits until the app is at the front again, so it never runs while the prompt is still up; if Find Mixers
/// leaves the screen meanwhile, `FindMixersFront.cancelWaiting()` ends the search without it. A retry never
/// retries, so each search scans at most twice, and the first-search trigger fires once per install. When the retry
/// also finds nothing, Find Mixers shows its usual note (Local Network on for ShowRecorder in Settings), or ShowKit's
/// when the retry's own replies were blocked.
public enum FindMixersRetry {
    /// Set once the first search of this install has run.
    public static let firstSearchDoneKey = "findMixersFirstSearchDone"

    /// Debug only (`LaunchFlags`): every Find Mixers scan answers nothing, so the empty state can be screenshot.
    public static let forceEmptyFlag = "-findMixersForceEmpty"

    /// Debug only (`LaunchFlags`): every Find Mixers scan answers nothing with its reads refused, so ShowKit's note about
    /// blocked replies can be screenshot.
    public static let forceBlockedFlag = "-findMixersForceBlocked"

    /// The pause before the retry, once the app is at the front: time for iOS to apply a just-granted access.
    public static let pause: Duration = .seconds(1)

    /// What a search found, and how many scans it took: 1, or 2 when it retried.
    public struct Outcome<Element> {
        public let found: [Element]
        /// ShowKit's note (`ScanReport.repliesBlockedNote`) from the scan that gave `found`; nil when that scan wasn't blocked.
        public let repliesBlockedNote: String?
        public let scans: Int
        public var retried: Bool { scans > 1 }
    }

    /// Runs one Find Mixers search: `scan`, and when it finds nothing and the Local Network prompt was likely just
    /// shown, waits for the app to be at the front, `pause`s and scans once more. Call it only when there is a network
    /// to search: with none, nothing is sent, no prompt shows, and the first search of the install is still to come.
    @MainActor
    public static func search<Element>(
        store: UserDefaults, front: FindMixersFront, pause: @MainActor () async -> Void,
        scan: @MainActor () async -> (found: [Element], repliesBlockedNote: String?)
    ) async -> Outcome<Element> {
        let isFirstSearch = !store.bool(forKey: firstSearchDoneKey)
        front.beginSearch()
        let (found, blockedNote) = await scan()
        store.set(true, forKey: firstSearchDoneKey)
        guard found.isEmpty, isFirstSearch || front.wasAwaySinceSearchBegan else {
            return Outcome(found: found, repliesBlockedNote: blockedNote, scans: 1)
        }
        // Released while waiting (Find Mixers left the screen): no retry, the empty result stands.
        guard await front.untilFront() else { return Outcome(found: found, repliesBlockedNote: blockedNote, scans: 1) }
        await pause()
        let (retryFound, retryBlockedNote) = await scan()
        return Outcome(found: retryFound, repliesBlockedNote: retryBlockedNote, scans: 2)
    }
}

/// Sendable when what it found is, so a test can await a search run in its own Task.
extension FindMixersRetry.Outcome: Sendable where Element: Sendable {}
