import BroadcastWave
import Synchronization

/// A stub that syncs nothing and counts every ticket at once, so the tests compile and fail (#602).
final class DriveSyncer: Sendable {
    struct Ticket: Equatable {
        var frames: [UInt64]
        var consumedFrames: Int
    }

    static let roundSeconds = 2
    static let plainPassAfter: Duration = .seconds(1)

    private let state: Mutex<Ticket>

    init(
        handles: [StemSyncHandle], confirmed: Ticket, now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        onSync: @escaping @Sendable () -> Void = {}, onRound: @escaping @Sendable (Duration) -> Void = { _ in }
    ) {
        state = Mutex(confirmed)
    }

    var confirmed: Ticket { state.withLock { $0 } }
    var error: (any Error)? { nil }
    var firstFullSyncError: Int32? { nil }
    var isFinished: Bool { true }

    func submit(_ ticket: Ticket) { state.withLock { $0 = ticket } }
    func freeze() {}
    func stop() {}
}
