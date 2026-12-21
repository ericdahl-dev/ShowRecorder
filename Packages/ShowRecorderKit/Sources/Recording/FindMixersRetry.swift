import Foundation

/// Whether the app is at the front, as Find Mixers sees it (#1470). The app passes its scene phase in; a system alert,
/// such as the Local Network prompt, takes the scene to inactive, so anything but active counts as away.
@MainActor
public final class FindMixersFront {
    public private(set) var isFront: Bool

    public init(isFront: Bool = true) {
        self.isFront = isFront
    }

    /// The scene phase changed: `isFront` is true for active.
    public func update(isFront: Bool) {
        self.isFront = isFront
    }
}

/// Find Mixers' one automatic retry (#1470). On iOS the first local-network send asks for Local Network access, and
/// the replies are lost while the prompt is up, so a fresh install's first search finds nothing.
public enum FindMixersRetry {
    /// Set once the first search of this install has run.
    public static let firstSearchDoneKey = "findMixersFirstSearchDone"

    /// Debug only (`LaunchFlags`): every Find Mixers scan answers nothing, so the empty state can be screenshot.
    public static let forceEmptyFlag = "-findMixersForceEmpty"

    /// What a search found, and how many scans it took: 1, or 2 when it retried.
    public struct Outcome<Element> {
        public let found: [Element]
        public let scans: Int
        public var retried: Bool { scans > 1 }
    }

    /// Runs one Find Mixers search.
    @MainActor
    public static func search<Element>(
        store: UserDefaults, front: FindMixersFront, pause: @MainActor () async -> Void,
        scan: @MainActor () async -> [Element]
    ) async -> Outcome<Element> {
        Outcome(found: await scan(), scans: 1)
    }
}
