import BroadcastWave
import Foundation
@testable import Recording
import Synchronization
import Testing

/// A clock moved by hand. It counts its looks, so a test can tell that the syncer has seen a time and let it pass.
private final class HandClock: Sendable {
    private let state = Mutex((now: ContinuousClock.now, looks: 0))
    var looks: Int { state.withLock { $0.looks } }

    func now() -> ContinuousClock.Instant {
        state.withLock { state in
            state.looks += 1
            return state.now
        }
    }

    func advance(by duration: Duration) { state.withLock { $0.now += duration } }
}

/// What the syncer's callbacks said, in order.
private final class Heard<Value: Sendable>: Sendable {
    private let values = Mutex<[Value]>([])
    var all: [Value] { values.withLock { $0 } }
    func add(_ value: Value) { values.withLock { $0.append(value) } }
}

/// Stem files on a pretend Drive: real files and real descriptors, with sync calls that fail or hang when a test says so.
private final class PretendDrive: @unchecked Sendable {
    enum Call: Hashable {
        case plain(Int)
        case full(Int)
        case close(Int)
    }

    let folder: URL
    private let stems: Int
    private let lock = NSLock()
    private var log: [Call] = []
    private var failures: [Call: Int32] = [:]
    private var gates: [Call: TestGate] = [:]
    private var descriptors: [Int: Int32] = [:]
    private var syncing: Set<Int> = []
    private var closedMidSync = false

    /// Makes `stems` empty Stem files.
    init(stems: Int) throws {
        self.stems = stems
        folder = FileManager.default.temporaryDirectory.appending(path: "DriveSyncerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for stem in 0..<stems { try Data().write(to: url(stem)) }
    }

    /// Another way to the same Stem files, with its own calls: what a writer that rejoins the Drive opens.
    init(sameFilesAs other: PretendDrive) {
        stems = other.stems
        folder = other.folder
    }

    func url(_ stem: Int) -> URL { folder.appending(path: "Stem \(stem).wav") }

    /// Every call so far, in order.
    var calls: [Call] { lock.withLock { log } }
    /// Every sync so far, in order.
    var syncs: [Call] { calls.filter { if case .close = $0 { false } else { true } } }
    var fullSyncs: Int { calls.filter { if case .full = $0 { true } else { false } }.count }
    var closes: Int { calls.count - syncs.count }
    /// Whether any descriptor was closed while a sync on it was running.
    var wasClosedMidSync: Bool { lock.withLock { closedMidSync } }

    /// The next `call` answers `code`.
    func fail(_ call: Call, with code: Int32) { lock.withLock { failures[call] = code } }

    /// From now on `call` hangs until the gate is opened.
    func hold(_ call: Call) -> TestGate {
        let gate = TestGate()
        lock.withLock { gates[call] = gate }
        return gate
    }

    /// One handle per Stem. The files they are made from are closed again here, as the writer's `finalize` does.
    func handles() throws -> [StemSyncHandle] {
        try (0..<stems).map { stem in
            let file = try FileHandle(forUpdating: url(stem))
            defer { try? file.close() }
            let calls = StemSyncCalls(
                plain: { [self] in sync(.plain(stem), stem, $0) }, full: { [self] in sync(.full(stem), stem, $0) },
                close: { [self] fd in
                    lock.withLock {
                        log.append(.close(stem))
                        if syncing.contains(stem) { closedMidSync = true }
                    }
                    return StemSyncCalls.system.close(fd)
                })
            return try StemSyncHandle(duplicating: file.fileDescriptor, calls: calls)
        }
    }

    private func sync(_ call: Call, _ stem: Int, _ fd: Int32) -> Int32 {
        let gate = lock.withLock {
            log.append(call)
            syncing.insert(stem)
            descriptors[stem] = fd
            return gates[call]
        }
        gate?.wait()
        return lock.withLock {
            syncing.remove(stem)
            return failures.removeValue(forKey: call) ?? 0
        }
    }

    /// Whether the descriptor `stem` was last synced through is still open on that Stem's file: not closed, and its number
    /// not handed to another file.
    func isOpen(_ stem: Int) -> Bool {
        guard let fd = lock.withLock({ descriptors[stem] }) else { return false }
        var open = stat(), file = stat()
        return fstat(fd, &open) == 0 && stat(url(stem).path, &file) == 0 && open.st_ino == file.st_ino && open.st_dev == file.st_dev
    }
}

/// `DriveSyncer` (#602): what it publishes and when, and what it does with errors, slow syncs and syncs that never return.
/// The sync calls are fakes, so this proves the app's logic, not what a real stick keeps.
@Suite("Drive syncer")
struct DriveSyncerTests {
    static let rates = [44_100, 48_000, 88_200, 96_000]
    static let stems = 3
    /// The Stem a round's full sync goes through.
    static let last = stems - 1

    /// The `number`th ticket of a Take at `rate`: a round's worth of audio each, after 1,000 frames from an earlier Take.
    static func ticket(_ number: Int, rate: Int = 48_000) -> DriveSyncer.Ticket {
        let frames = number * rate * DriveSyncer.roundSeconds
        return .init(frames: Array(repeating: UInt64(frames), count: stems), consumedFrames: 1_000 + frames)
    }

    private let clock = HandClock()
    private let drive: PretendDrive

    init() throws { drive = try PretendDrive(stems: Self.stems) }

    private func cleanUp() { try? FileManager.default.removeItem(at: drive.folder) }

    private func makeSyncer(
        rate: Int = 48_000, onSync: @escaping @Sendable () -> Void = {}, onRound: @escaping @Sendable (Duration) -> Void = { _ in }
    ) throws -> DriveSyncer {
        DriveSyncer(
            handles: try drive.handles(), confirmed: Self.ticket(0, rate: rate), now: { [clock] in clock.now() }, onSync: onSync,
            onRound: onRound)
    }

    /// Waits until the syncer has looked at the clock and found nothing to do.
    private func letItLook() async throws {
        let looks = clock.looks
        try await waitUntil { clock.looks >= looks + 3 }
    }

    // MARK: - Rounds

    @Test("A round syncs every Stem, then makes one full sync, and only then counts its ticket", arguments: rates)
    func roundConfirmsItsTicket(rate: Int) async throws {
        defer { cleanUp() }
        let gate = drive.hold(.full(Self.last))
        defer { gate.open() }
        let syncer = try makeSyncer(rate: rate)
        defer { syncer.stop() }
        #expect(syncer.confirmed == Self.ticket(0, rate: rate))

        syncer.submit(Self.ticket(1, rate: rate))
        try await waitUntil { drive.fullSyncs == 1 }
        #expect(drive.syncs == [.plain(0), .plain(1), .plain(2), .full(Self.last)])
        #expect(syncer.confirmed == Self.ticket(0, rate: rate), "the full sync hasn't returned")

        gate.open()
        try await waitUntil { syncer.confirmed == Self.ticket(1, rate: rate) }
        #expect(syncer.error == nil)
        #expect(syncer.firstFullSyncError == nil)
    }

    @Test("A round cut short at any Stem, or at the full sync, publishes nothing", arguments: rates, 0...stems)
    func unfinishedRoundPublishesNothing(rate: Int, step: Int) async throws {
        defer { cleanUp() }
        let syncer = try makeSyncer(rate: rate)
        syncer.submit(Self.ticket(1, rate: rate))
        try await waitUntil { syncer.confirmed == Self.ticket(1, rate: rate) }

        let call: PretendDrive.Call = step == Self.stems ? .full(Self.last) : .plain(step)
        let gate = drive.hold(call)
        defer { gate.open() }
        drive.fail(call, with: EIO)
        let before = drive.syncs.count
        syncer.submit(Self.ticket(2, rate: rate))
        try await waitUntil { drive.syncs.count == before + step + 1 }
        #expect(syncer.confirmed == Self.ticket(1, rate: rate))

        gate.open()
        try await waitUntil { syncer.isFinished }
        #expect(syncer.confirmed == Self.ticket(1, rate: rate))
        #expect(syncer.error as? StemSyncError == .failed(errno: EIO))
    }

    @Test("Rounds slower than the tickets never queue: the newest ticket is next, and those it replaced are skipped", arguments: rates)
    func slowRoundsNeverQueue(rate: Int) async throws {
        defer { cleanUp() }
        let lengths = Heard<Duration>()
        var gate = drive.hold(.full(Self.last))
        defer { gate.open() }
        let syncer = try makeSyncer(rate: rate, onRound: { lengths.add($0) })
        defer { syncer.stop() }

        syncer.submit(Self.ticket(1, rate: rate))
        // Each round takes 4.5 s, while two more tickets come: tickets 1, 3 and 5 get a round, and then 7.
        for round in 1...3 {
            let number = round * 2 - 1
            try await waitUntil { drive.fullSyncs == round }
            syncer.submit(Self.ticket(number + 1, rate: rate))
            syncer.submit(Self.ticket(number + 2, rate: rate))
            clock.advance(by: .milliseconds(4_500))
            let next = drive.hold(.full(Self.last))
            gate.open()
            gate = next
            try await waitUntil { syncer.confirmed == Self.ticket(number, rate: rate) }
        }
        try await waitUntil { drive.fullSyncs == 4 }
        #expect(drive.syncs.count == 4 * (Self.stems + 1), "no plain pass between rounds that follow each other")
        #expect(lengths.all == Array(repeating: .milliseconds(4_500), count: 3))
    }

    @Test("After a second with no round, every Stem gets one plain sync, and nothing is counted")
    func plainPassAfterAQuietSecond() async throws {
        defer { cleanUp() }
        let syncer = try makeSyncer()
        defer { syncer.stop() }
        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.confirmed == Self.ticket(1) }
        try await letItLook()
        let round: [PretendDrive.Call] = [.plain(0), .plain(1), .plain(2), .full(Self.last)]

        clock.advance(by: DriveSyncer.plainPassAfter - .milliseconds(1))
        try await letItLook()
        #expect(drive.syncs == round)

        clock.advance(by: .milliseconds(1))
        try await waitUntil { drive.syncs.count >= round.count + Self.stems }
        try await letItLook()
        #expect(drive.syncs == round + [.plain(0), .plain(1), .plain(2)], "one pass, and no full sync")
        #expect(syncer.confirmed == Self.ticket(1))
    }

    @Test("Real Stems are synced with the real calls, through the handles they give", arguments: rates)
    func realStems(rate: Int) async throws {
        defer { cleanUp() }
        let info = StemWriter.Info(
            sampleRate: rate, description: "USB 01", originator: "ShowRecorder", timeReference: 0,
            originationDate: Date(timeIntervalSince1970: 0))
        let stems = try (0..<2).map { try StemWriter(url: drive.folder.appending(path: "Real \($0).wav"), info: info) }
        let returned = Heard<Bool>()
        let syncer = DriveSyncer(
            handles: try stems.compactMap { try $0.syncHandle() }, confirmed: .init(frames: [0, 0], consumedFrames: 0),
            now: { [clock] in clock.now() }, onSync: { returned.add(true) })
        for stem in stems {
            try [Float](repeating: 0.25, count: rate).withUnsafeBufferPointer { try stem.append($0) }
            try stem.writeSizes()
        }

        let ticket = DriveSyncer.Ticket(frames: stems.map(\.frameCount), consumedFrames: rate)
        syncer.submit(ticket)
        try await waitUntil { syncer.confirmed == ticket || syncer.isFinished }
        syncer.stop()
        try await waitUntil { syncer.isFinished }

        #expect(syncer.confirmed == ticket)
        #expect(syncer.error == nil)
        #expect(returned.all.count == stems.count + 1, "each Stem, then the full sync")
        for stem in stems { try stem.finalize() }
    }

    // MARK: - Errors

    @Test("A full sync refused the first time, whatever the code: plain syncs count from then on, and the code is kept",
          arguments: [ENOTSUP, EOPNOTSUPP, EIO])
    func firstRefusalMeansPlainCounts(code: Int32) async throws {
        defer { cleanUp() }
        drive.fail(.full(Self.last), with: code)
        let syncer = try makeSyncer()
        defer { syncer.stop() }

        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.confirmed == Self.ticket(1) }
        #expect(syncer.firstFullSyncError == code)
        syncer.submit(Self.ticket(2))
        try await waitUntil { syncer.confirmed == Self.ticket(2) }

        #expect(syncer.firstFullSyncError == code)
        #expect(syncer.error == nil)
        #expect(drive.fullSyncs == 1, "not asked again")
    }

    @Test("A full sync that fails after one has worked fails the Copy, though its plain sync passes, and is never retried",
          arguments: [ENOTSUP, EIO])
    func laterErrorIsFatal(code: Int32) async throws {
        defer { cleanUp() }
        let syncer = try makeSyncer()
        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.confirmed == Self.ticket(1) }

        drive.fail(.full(Self.last), with: code)
        syncer.submit(Self.ticket(2))
        try await waitUntil { syncer.isFinished }

        #expect(syncer.error as? StemSyncError == .failed(errno: code))
        #expect(syncer.confirmed == Self.ticket(1))
        #expect(syncer.firstFullSyncError == nil)
        #expect(drive.syncs.suffix(2) == [.full(Self.last), .plain(Self.last)], "nothing after the handle's own fallback")
    }

    @Test("A plain sync that fails in a Copy's first round fails the Copy, at any Stem", arguments: 0..<stems)
    func failedPlainSyncFailsTheCopy(stem: Int) async throws {
        defer { cleanUp() }
        drive.fail(.plain(stem), with: ENXIO)
        let syncer = try makeSyncer()

        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.isFinished }

        #expect(syncer.error as? StemSyncError == .failed(errno: ENXIO))
        #expect(syncer.confirmed == Self.ticket(0))
        #expect(drive.syncs == (0...stem).map { .plain($0) })
    }

    @Test("A plain sync that fails in the pass between rounds fails the Copy too")
    func failedPlainPassFailsTheCopy() async throws {
        defer { cleanUp() }
        let syncer = try makeSyncer()
        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.confirmed == Self.ticket(1) }
        try await letItLook()

        drive.fail(.plain(1), with: EIO)
        clock.advance(by: DriveSyncer.plainPassAfter)
        try await waitUntil { syncer.isFinished }

        #expect(syncer.error as? StemSyncError == .failed(errno: EIO))
        #expect(syncer.confirmed == Self.ticket(1))
    }

    // MARK: - Freeze and stop

    @Test("A frozen syncer publishes nothing, even when the round's last sync then returns", arguments: rates)
    func frozenSyncerPublishesNothing(rate: Int) async throws {
        defer { cleanUp() }
        let gate = drive.hold(.full(Self.last))
        defer { gate.open() }
        let syncer = try makeSyncer(rate: rate)
        syncer.submit(Self.ticket(1, rate: rate))
        try await waitUntil { drive.fullSyncs == 1 }

        syncer.freeze()
        syncer.submit(Self.ticket(2, rate: rate))
        gate.open()
        try await waitUntil { syncer.isFinished }

        #expect(syncer.confirmed == Self.ticket(0, rate: rate))
        #expect(syncer.error == nil)
        #expect(drive.syncs.count == Self.stems + 1, "and it starts no other round")
    }

    @Test("Stop ends the syncer after the sync it is in, not the round, and that sync's error is reported", arguments: [0, EIO])
    func stopDuringARound(code: Int32) async throws {
        defer { cleanUp() }
        let gate = drive.hold(.plain(1))
        defer { gate.open() }
        drive.fail(.plain(1), with: code)
        let syncer = try makeSyncer()
        syncer.submit(Self.ticket(1))
        try await waitUntil { drive.syncs.count == 2 }

        syncer.stop()
        #expect(!syncer.isFinished)
        gate.open()
        try await waitUntil { syncer.isFinished }

        #expect(drive.syncs == [.plain(0), .plain(1)])
        #expect(syncer.confirmed == Self.ticket(0))
        let expected: StemSyncError? = code == 0 ? nil : .failed(errno: code)
        #expect(syncer.error as? StemSyncError == expected)
    }

    @Test("Each sync that returns is told, whether it worked or not, and one that hangs isn't")
    func syncsThatReturnAreTold() async throws {
        defer { cleanUp() }
        let returned = Heard<Bool>()
        let gate = drive.hold(.plain(2))
        defer { gate.open() }
        drive.fail(.plain(2), with: EIO)
        let syncer = try makeSyncer(onSync: { returned.add(true) })

        syncer.submit(Self.ticket(1))
        try await waitUntil { drive.syncs.count == 3 }
        #expect(returned.all.count == 2)
        gate.open()
        try await waitUntil { syncer.isFinished }
        #expect(returned.all.count == 3)
    }

    // MARK: - Handles

    @Test("A sync that hangs keeps every descriptor open after Stop, a freeze and everyone letting go; they close once it returns",
          arguments: 0...stems)
    func handlesOutliveAHungSync(step: Int) async throws {
        defer { cleanUp() }
        var syncer: DriveSyncer? = try makeSyncer()
        syncer?.submit(Self.ticket(1))
        try await waitUntil { syncer?.confirmed == Self.ticket(1) }
        let gate = drive.hold(step == Self.stems ? .full(Self.last) : .plain(step))
        defer { gate.open() }
        let before = drive.syncs.count
        syncer?.submit(Self.ticket(2))
        try await waitUntil { drive.syncs.count == before + step + 1 }

        syncer?.stop()
        syncer?.freeze()
        syncer = nil
        // Files opened now would get the number of any descriptor closed too early.
        let others = try (0..<8).map { _ in try FileHandle(forReadingFrom: URL(filePath: "/dev/null")) }
        for stem in 0..<Self.stems { #expect(drive.isOpen(stem), "Stem \(stem)") }
        #expect(drive.closes == 0)

        gate.open()
        try await waitUntil { drive.closes == Self.stems }
        #expect(!drive.wasClosedMidSync)
        #expect(Set(drive.calls.suffix(Self.stems)) == [.close(0), .close(1), .close(2)], "each once, after the last sync")
        for other in others { try other.close() }
    }

    @Test("A syncer left behind for good keeps its descriptors, and the next one on the same Stems works")
    func syncerLeftBehind() async throws {
        defer { cleanUp() }
        var stuck: DriveSyncer? = try makeSyncer()
        stuck?.submit(Self.ticket(1))
        try await waitUntil { stuck?.confirmed == Self.ticket(1) }
        let gate = drive.hold(.plain(1))
        // Only so the test leaves no thread behind.
        defer { gate.open() }
        let before = drive.syncs.count
        stuck?.submit(Self.ticket(2))
        try await waitUntil { drive.syncs.count == before + 2 }
        stuck?.freeze()
        stuck = nil

        // The Drive rejoins: another writer, with its own handles on the same files.
        let again = PretendDrive(sameFilesAs: drive)
        let next = DriveSyncer(handles: try again.handles(), confirmed: Self.ticket(1))
        next.submit(Self.ticket(3))
        try await waitUntil { next.confirmed == Self.ticket(3) }
        next.stop()
        try await waitUntil { again.closes == Self.stems }

        for stem in 0..<Self.stems { #expect(drive.isOpen(stem), "Stem \(stem)") }
        #expect(drive.closes == 0)
    }

    @Test("A syncer that has ended lets go of its handles, though its owner still reads its counts")
    func endedSyncerHoldsNoHandle() async throws {
        defer { cleanUp() }
        let syncer = try makeSyncer()
        syncer.submit(Self.ticket(1))
        try await waitUntil { syncer.confirmed == Self.ticket(1) }
        #expect(drive.closes == 0)

        syncer.stop()
        try await waitUntil { drive.closes == Self.stems }
        #expect(syncer.confirmed == Self.ticket(1))
    }
}
