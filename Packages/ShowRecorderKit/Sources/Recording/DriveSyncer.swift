import BroadcastWave
import Foundation
import Synchronization

/// Makes one Drive Copy's Stems safe on the Drive while the Take runs, on its own thread, so the writer never waits for a
/// sync (#602). The writer leaves a ticket: how much of each Stem it has written, sizes included. A round plain-syncs every
/// Stem, then makes one full sync, which empties the Drive's own cache for all of them. Only then does the ticket count.
///
/// The audio thread has no part in it. The lock is held to copy a few values, never during a sync.
///
/// Handles: only the syncer's thread holds them, for as long as it runs. Nothing here calls `close()`; each closes itself
/// when its last user lets go, so none can close during a sync. A syncer whose sync never returns keeps them, and its thread.
/// Whoever starts a syncer must end it, with `stop()` or `freeze()`: letting go of it isn't enough.
final class DriveSyncer: Sendable {
    /// What the writer has written so far. For a Stem with no sync handle, the writer calls `commitHeader()` before the ticket,
    /// as it does today: a round doesn't touch that one.
    struct Ticket: Equatable {
        /// Frames in each Stem, in channel order.
        var frames: [UInt64]
        /// The ring's `consumedFrames`: audio already in the Stems.
        var consumedFrames: Int
    }

    // How often to sync. A timing run on a slow stick may still change these; the most audio a Drive only Take leaves
    // unconfirmed before its stand-in starts belongs here too.
    /// Seconds of audio the writer writes between tickets.
    static let roundSeconds = 2
    /// How long without a round before every Stem gets a plain sync, so the next round has less to push out.
    static let plainPassAfter: Duration = .seconds(1)

    private struct State {
        var confirmed: Ticket
        /// The one ticket slot: a newer ticket replaces a waiting one.
        var waiting: Ticket?
        var isStopping = false
        var isFrozen = false
        var isFinished = false
        var error: (any Error)?
        var firstFullSyncError: Int32?
    }
    private let state: Mutex<State>
    private let now: @Sendable () -> ContinuousClock.Instant
    private let onSync: @Sendable () -> Void
    private let onRound: @Sendable (Duration) -> Void

    private struct Stopped: Error {}

    /// Starts the syncer's thread.
    /// - Parameters:
    ///   - handles: from each Stem's `syncHandle()`, on the writer's thread.
    ///   - confirmed: what counts before the first round: the frames a resumed Stem starts with, and the ring's count now.
    ///   - now: the clock; tests move it by hand.
    ///   - onSync: called on the syncer's thread after each sync that returns, whether it worked or not.
    ///   - onRound: told how long each finished round took, on the syncer's thread.
    init(
        handles: [StemSyncHandle], confirmed: Ticket, now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        onSync: @escaping @Sendable () -> Void = {}, onRound: @escaping @Sendable (Duration) -> Void = { _ in }
    ) {
        state = Mutex(State(confirmed: confirmed))
        self.now = now
        self.onSync = onSync
        self.onRound = onRound
        // Not stored: a Thread keeps its block, and with it the handles, for as long as it is held.
        let thread = Thread { [self] in run(handles) }
        thread.name = "ShowRecorder Drive syncer"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// The last ticket a whole round has covered. It only moves forward.
    var confirmed: Ticket { state.withLock { $0.confirmed } }

    /// The error that ended this syncer: the Copy has failed. Final once `isFinished`.
    var error: (any Error)? { state.withLock { $0.error } }

    /// Why this Drive's first full sync failed, if it did: plain syncs count for this Copy.
    var firstFullSyncError: Int32? { state.withLock { $0.firstFullSyncError } }

    /// Whether the last sync has returned and no other will start.
    var isFinished: Bool { state.withLock { $0.isFinished } }

    /// Leaves a ticket for the next round. Call `writeSizes()` on every Stem first, so the round covers the sizes too.
    func submit(_ ticket: Ticket) { state.withLock { $0.waiting = ticket } }

    /// Ends the syncer after the sync it is in, without waiting. A round that sync completes still counts.
    func stop() { state.withLock { $0.isStopping = true } }

    /// Stops, and from now on publishes nothing, not even a round whose last sync is about to return. Call it before the Copy
    /// is marked failed, given up or retired.
    func freeze() {
        state.withLock {
            $0.isFrozen = true
            $0.isStopping = true
        }
    }

    private func run(_ handles: [StemSyncHandle]) {
        do {
            var fullSyncWorked = false
            var lastSync = now()
            while true {
                try checkStopping()
                if let ticket = takeTicket() {
                    let start = now()
                    try plainSync(handles)
                    try fullSync(handles, worked: &fullSyncWorked)
                    state.withLock { if !$0.isFrozen { $0.confirmed = ticket } }
                    onRound(now() - start)
                } else if now() - lastSync >= Self.plainPassAfter {
                    try plainSync(handles)
                } else {
                    Thread.sleep(forTimeInterval: 0.02)
                    continue
                }
                lastSync = now()
            }
        } catch is Stopped {
        } catch {
            state.withLock { $0.error = error }
        }
        state.withLock { $0.isFinished = true }
    }

    private func takeTicket() -> Ticket? {
        state.withLock { state in
            defer { state.waiting = nil }
            return state.waiting
        }
    }

    private func checkStopping() throws {
        if state.withLock({ $0.isStopping }) { throw Stopped() }
    }

    private func plainSync(_ handles: [StemSyncHandle]) throws {
        for handle in handles { try sync(handle, .plain) }
    }

    /// One full sync, which covers every Stem already plain-synced. The first one decides: if it fails while its plain sync
    /// passes, plain syncs count for this Copy. After one has worked, a failure is never retried: the system may report a write
    /// error only once, and the retry would confirm lost audio.
    private func fullSync(_ handles: [StemSyncHandle], worked: inout Bool) throws {
        guard let handle = handles.last, firstFullSyncError == nil else { return }
        guard case .fellBack(let code) = try sync(handle, .full) else {
            worked = true
            return
        }
        if worked { throw StemSyncError.failed(errno: code) }
        state.withLock { $0.firstFullSyncError = code }
    }

    @discardableResult
    private func sync(_ handle: StemSyncHandle, _ strength: StemSyncStrength) throws -> StemSyncOutcome {
        try checkStopping()
        defer { onSync() }
        return try handle.sync(strength)
    }
}
