import AudioIO
import BroadcastWave
import Destinations
import Foundation
@testable import Recording
import Synchronization
import TakeFile
import Testing

/// Drive only (#602): the Drive fails as Stop is pressed, or while the Take is being saved, after the last check that could
/// have started a stand-in. The standby still holds the last seconds in memory, so Stop writes them to the Device.
@MainActor
@Suite("Stand-in at Stop")
struct StandInAtStopTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "StandInAtStopTests-\(UUID().uuidString)")
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }
    var deviceTake: URL { device.appending(path: "2026-10-06 Show/Take 01") }
    var driveTake: URL { drive.appending(path: "2026-10-06 Show/Take 01") }
    let stems = ["01 USB 01.wav", "02 USB 02.wav"]

    init() throws {
        try FileManager.default.createDirectory(at: root.appending(path: "Drive"), withIntermediateDirectories: true)
    }

    /// The rate, which Stop (inline on the main thread, or off it), and whether the two channels are one stereo Stem.
    struct Stop: CustomTestStringConvertible, Sendable {
        var rate: Int
        var isAsync: Bool
        var isPair = false
        var testDescription: String { "\(rate) Hz, \(isAsync ? "async" : "inline") Stop\(isPair ? ", stereo pair" : "")" }
        static let all = [44_100, 48_000, 88_200, 96_000].flatMap { rate in [Stop(rate: rate, isAsync: false), Stop(rate: rate, isAsync: true)] }
        static let pairs = all.map { Stop(rate: $0.rate, isAsync: $0.isAsync, isPair: true) }
        static let allWithPairs = all + pairs
    }

    /// What the Drive does, with no check of the Destinations run after it.
    enum Fault: CaseIterable, Sendable {
        /// A write fails during the Take.
        case failsWithNoCheck
        /// A write under way at Stop fails.
        case failsWhileDraining
        /// Every write works, then closing the Stems fails.
        case failsAtClose
        /// It stalls until its ring overflows, then carries on and closes well.
        case overflows
    }

    /// A Stem that takes `limit` frames. The write past them waits on `gate`, if there is one, then fails if `fails`. With
    /// `firstMarkersFail` the first write of Markers fails, and later ones work.
    final class FaultyStem: StemSink, @unchecked Sendable {
        struct Failure: Error {}
        let inner: StemWriter
        let limit: Int
        let gate: TestGate?
        let fails: Bool
        let closeFails: Bool
        var firstMarkersFail: Bool
        init(
            _ inner: StemWriter, limit: Int = .max, gate: TestGate? = nil, fails: Bool = false, closeFails: Bool = false,
            firstMarkersFail: Bool = false
        ) {
            self.inner = inner
            self.limit = limit
            self.gate = gate
            self.fails = fails
            self.closeFails = closeFails
            self.firstMarkersFail = firstMarkersFail
        }
        var frameCount: UInt64 { inner.frameCount }
        func append(_ samples: UnsafeBufferPointer<Float>) throws {
            if Int(inner.frameCount) + samples.count / inner.channels > limit {
                gate?.wait()
                if fails { throw Failure() }
            }
            try inner.append(samples)
        }
        func commitHeader() throws { try inner.commitHeader() }
        func finalize() throws {
            try inner.finalize()
            if closeFails { throw Failure() }
        }
        @discardableResult func setMarkers(_ markers: [StemMarker]) throws -> Int {
            if firstMarkersFail {
                firstMarkersFail = false
                throw Failure()
            }
            return try inner.setMarkers(markers)
        }
    }

    /// A Drive only recorder that checks its Destinations only when told to.
    func recorder(
        _ stop: Stop, stopTimeout: Duration = .seconds(30), preRollSeconds: Double = 0,
        writeAbandoned: @escaping @Sendable (TakeMetadata, URL) -> Void = { try? $0.write(to: $1) },
        standInStem: @escaping (StemWriter) throws -> any StemSink = { $0 }, driveStem: @escaping (StemWriter) -> any StemSink
    ) -> Recorder {
        let drive = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay }, preRollSeconds: preRollSeconds,
            makeStem: { url, info, resuming in
                let real = try StemWriter.open(url: url, info: info, resumingAt: resuming)
                if url.path.contains("/Stand-in ") { return try standInStem(real) }
                return url.path.hasPrefix(drive.path) ? driveStem(real) : real
            }, destinationCheckInterval: nil, writerStopTimeout: stopTimeout, driveStallLimit: .seconds(60), writeAbandoned: writeAbandoned,
            asyncStopAvailable: { stop.isAsync }, stereoPairAvailable: { stop.isPair })
        recorder.recordTo = .drive
        return recorder
    }

    /// The first sample, in the `frames` frames of the Stem at `url`, that isn't what was delivered to `channels` from Take frame
    /// `start` on; nil when all are. (Not an `==` in an expectation: a failure would work out the difference between hundreds of
    /// thousands of samples.)
    func firstMismatch(in url: URL, channels: Range<Int>, from start: Int = 0, frames: Int) throws -> Int? {
        let samples = try StemWriter.readSamples(url: url, frames: 0..<frames)
        guard samples.count == frames * channels.count else { return 0 }
        let sample = counting()
        return samples.indices.first { samples[$0] != sample(start + $0 / channels.count, channels.lowerBound + $0 % channels.count) }
    }

    /// The Drive's Stems hold every sample of a Take of `frames` frames, and nothing of it is on the Device.
    func expectWholeOnDrive(frames: Int, isPair: Bool = false, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let files = isPair ? [("Stereo.wav", 0..<2)] : [(stems[0], 0..<1), (stems[1], 1..<2)]
        for (stem, channels) in files {
            let url = driveTake.appending(path: stem)
            #expect(try StemFile.inspect(url).frameCount == UInt64(frames), "\(stem)'s length", sourceLocation: sourceLocation)
            #expect(try firstMismatch(in: url, channels: channels, frames: frames) == nil, "\(stem)'s first wrong sample", sourceLocation: sourceLocation)
        }
        #expect(!FileManager.default.fileExists(atPath: deviceTake.path), "the Take is still on the Device", sourceLocation: sourceLocation)
    }

    @Test("A Drive that fails as Stop is pressed or while saving loses nothing: Stop writes the stand-in, and Repair moves it to the Drive (#602)",
          arguments: Fault.allCases, Stop.allWithPairs)
    func driveFailsAtStop(fault: Fault, stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = TestGate()
        defer { gate.open() }
        // Past the header commit at 2 s, before the next.
        let limit = fault == .overflows ? stop.rate / 2 : stop.rate * 22 / 10
        let recorder = recorder(stop) { real in
            switch fault {
            case .failsWithNoCheck: FaultyStem(real, limit: limit, fails: true)
            case .failsWhileDraining: FaultyStem(real, limit: limit, gate: gate, fails: true)
            case .failsAtClose: FaultyStem(real, closeFails: true)
            case .overflows: FaultyStem(real, limit: limit, gate: gate)
            }
        }
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliver(limit, to: audio, recorder, block: 4_800, sample: counting())
        var total = limit + stop.rate * 3 / 10
        switch fault {
        case .failsWithNoCheck:
            deliver(total - limit, from: limit, to: audio, block: 480, sample: counting())
            try await waitUntil { recorder.copies[.drive] == .interrupted }
        case .failsWhileDraining:
            deliver(total - limit, from: limit, to: audio, block: 480, sample: counting())
            // From another thread: an inline Stop holds this one.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { gate.open() }
        case .failsAtClose:
            try await deliver(total - limit, from: limit, to: audio, recorder, block: 4_800, sample: counting())
        case .overflows:
            // More than the Drive's 4 s ring holds, a second at a time so that the standby keeps up.
            total = limit + stop.rate * 5
            for second in 0..<5 {
                deliver(stop.rate, from: limit + second * stop.rate, to: audio, block: 480, sample: counting())
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(recorder.droppedFrameCount > 0)
            gate.open()
            try await waitUntil { recorder.bufferedFrameCount == 0 }
        }

        try await recorder.stopTake()
        await recorder.waitForRepair()

        #expect(recorder.copies[.drive] == .repaired)
        try expectWholeOnDrive(frames: total, isPair: stop.isPair)
        let metadata = try TakeMetadata.read(fromTakeFolder: driveTake)
        #expect(metadata.dropouts.isEmpty, "nothing was lost")
        #expect(metadata.gaps.allSatisfy { $0.copy == .drive } && metadata.gaps.last?.end == metadata.repairs.last?.end)
    }

    @Test("A Drive that hangs until Stop gives it up: the stand-in still gets time of its own, and moves to the Drive later (#602)", arguments: Stop.all)
    func driveFailsAtStopUsingItsWholeTimeLimit(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = TestGate()
        defer { gate.open() }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let recorder = recorder(stop, stopTimeout: .seconds(1)) { FaultyStem($0, limit: limit, gate: gate) }
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliver(limit, to: audio, recorder, block: 4_800, sample: counting())
        deliver(total - limit, from: limit, to: audio, block: 480, sample: counting())

        try await recorder.stopTake()
        await recorder.waitForRepair()

        let metadata = try #require(try? TakeMetadata.read(fromTakeFolder: deviceTake), "the Device has no Take.json: no stand-in was written")
        let standIn = try #require(metadata.standIns?.first)
        #expect((stop.rate * 2...limit).contains(standIn.start), "it starts at the Drive's last header commit")
        #expect(standIn.end == total)
        #expect(metadata.gaps == [.init(copy: .drive, start: standIn.start, end: total)])
        #expect(metadata.dropouts.isEmpty)
        for (channel, stem) in stems.enumerated() {
            let url = deviceTake.appending(path: standIn.folderName).appending(path: stem)
            #expect(try StemFile.inspect(url).frameCount == UInt64(total - standIn.start), "\(stem)'s length")
            #expect(try firstMismatch(in: url, channels: channel..<channel + 1, from: standIn.start, frames: total - standIn.start) == nil, "\(stem)'s first wrong sample")
        }
        #expect(recorder.copies[.device] == .standInKept)

        // The Drive lets go of the write it hung on; then the stand-in can move.
        gate.open()
        var moves: [StandInMove.Result] = []
        let deadline = ContinuousClock.now + hangGuard
        while moves.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            moves = await recorder.moveDriveOnlyTakes()
        }
        #expect(moves.map(\.outcome) == [.moved])
        try expectWholeOnDrive(frames: total)
    }

    @Test("A stand-in started during the Take that gets no more audio before Stop has all its channels, both sides of a pair too (#602)",
          arguments: Stop.allWithPairs)
    func standInWithNoAudioBeforeStop(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let recorder = recorder(stop) { FaultyStem($0, limit: limit, fails: true) }
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try await recordPastTheDrive(limit: limit, total: total, audio, recorder)
        await recorder.checkDestinations()

        try await recorder.stopTake()
        await recorder.waitForRepair()

        #expect(recorder.copies[.drive] == .repaired)
        try expectWholeOnDrive(frames: total, isPair: stop.isPair)
    }

    /// Records `total` frames on a Drive that fails after `limit`, and gives the standby time to take them all.
    func recordPastTheDrive(limit: Int, total: Int, _ audio: FakeAudioDevice, _ recorder: Recorder) async throws {
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliver(limit, to: audio, recorder, block: 4_800, sample: counting())
        deliver(total - limit, from: limit, to: audio, block: 480, sample: counting())
        try await waitUntil { recorder.copies[.drive] == .interrupted }
        try await Task.sleep(for: .milliseconds(100))
    }

    struct Full: Error {}

    @Test("A stand-in that can't be opened at Stop, on a full Device, leaves nothing there, and the summary says the Repair failed (#602)",
          arguments: Stop.allWithPairs)
    func standInCannotBeOpened(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let recorder = recorder(stop, standInStem: { _ in throw Full() }, driveStem: { FaultyStem($0, limit: limit, fails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try await recordPastTheDrive(limit: limit, total: total, audio, recorder)

        try await recorder.stopTake()
        await recorder.waitForRepair()

        #expect(!FileManager.default.fileExists(atPath: deviceTake.path), "an empty Take is left on the Device")
        let metadata = try TakeMetadata.read(fromTakeFolder: driveTake)
        #expect(metadata.standIns == nil, "Take.json lists a stand-in that has no audio")
        #expect(metadata.gaps.last?.end == total)
        #expect(CopySummary.ofLastTake(recorder.copies, dropoutCount: recorder.dropoutCount)?.text == "Drive copy: Repair failed")
    }

    @Test("A stereo pair's stand-in whose first open fails isn't opened again for the other side: its silence is never a Repair (#602)",
          arguments: Stop.pairs, [false, true])
    func pairWhoseFirstOpenFails(stop: Stop, startedDuringTheTake: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let hasFailed = Atomic<Bool>(false)
        let recorder = recorder(stop, standInStem: { real in
            if !hasFailed.exchange(true, ordering: .relaxed) { throw Full() }
            return real
        }, driveStem: { FaultyStem($0, limit: limit, fails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try await recordPastTheDrive(limit: limit, total: total, audio, recorder)
        if startedDuringTheTake { await recorder.checkDestinations() }

        try await recorder.stopTake()
        await recorder.waitForRepair()

        #expect(recorder.copies[.drive] == .repairFailed)
        if startedDuringTheTake {
            // Its Take.json listed the stand-in during the Take, so the Device's Take stays.
            #expect(FileManager.default.fileExists(atPath: deviceTake.path), "the Device's Take was deleted")
        } else {
            #expect(CopySummary.ofLastTake(recorder.copies, dropoutCount: recorder.dropoutCount)?.text == "Drive copy: Repair failed")
            #expect(!FileManager.default.fileExists(atPath: deviceTake.path), "an empty Take is left on the Device")
            #expect(try TakeMetadata.read(fromTakeFolder: driveTake).standIns == nil)
        }
    }

    @Test("A stereo pair's stand-in whose first Markers can't be written keeps both sides (#602)", arguments: Stop.pairs)
    func pairWhoseFirstMarkersFail(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let recorder = recorder(
            stop, standInStem: { FaultyStem($0, firstMarkersFail: true) }, driveStem: { FaultyStem($0, limit: limit, fails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try await recordPastTheDrive(limit: limit, total: total, audio, recorder)
        #expect(recorder.addMarker(named: "End"))

        try await recorder.stopTake()
        await recorder.waitForRepair()

        #expect(recorder.copies[.drive] == .repaired)
        try expectWholeOnDrive(frames: total, isPair: true)
    }

    @Test("When one Stem of a stand-in can't be opened at Stop, the other's audio stays on the Device (#602)", arguments: Stop.all, [0, 1])
    func oneStandInStemCannotBeOpened(stop: Stop, failing: Int) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let failingFile = stems[failing], good = 1 - failing
        let recorder = recorder(stop, standInStem: { real in
            if real.url.lastPathComponent == failingFile { throw Full() }
            return real
        }, driveStem: { FaultyStem($0, limit: limit, fails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try await recordPastTheDrive(limit: limit, total: total, audio, recorder)

        try await recorder.stopTake()
        await recorder.waitForRepair()

        let standIn = try #require(try TakeMetadata.read(fromTakeFolder: deviceTake).standIns?.first)
        let url = deviceTake.appending(path: standIn.folderName).appending(path: stems[good])
        #expect(try StemFile.inspect(url).frameCount == UInt64(total - standIn.start))
        #expect(try firstMismatch(in: url, channels: good..<good + 1, from: standIn.start, frames: total - standIn.start) == nil)
        #expect(recorder.copies[.device] == .standInKept)
    }

    @Test("The Drive and then the Device hang: Stop gives up on both, and the stand-in is reported given up (#602)", arguments: [
        Stop(rate: 48_000, isAsync: false), Stop(rate: 48_000, isAsync: true),
    ])
    func bothHangAtStop(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = TestGate()
        defer { gate.open() }
        let abandoned = Mutex<[URL]>([])
        let recorder = recorder(
            stop, stopTimeout: .seconds(1), writeAbandoned: { _, folder in abandoned.withLock { $0.append(folder.standardizedFileURL) } },
            standInStem: { FaultyStem($0, limit: 0, gate: gate) }, driveStem: { FaultyStem($0, limit: 105_600, gate: gate) })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliver(105_600, to: audio, recorder, block: 4_800, sample: counting())
        deliver(14_400, from: 105_600, to: audio, block: 480, sample: counting())

        let started = ContinuousClock.now
        try await recorder.stopTake()
        // Far below the gate's `hangGuard`; see StopNeverBlocksTests for why not tighter.
        #expect(ContinuousClock.now - started < .seconds(30), "Stop waited on a hung Destination")
        await recorder.waitForRepair()

        #expect(Set(abandoned.withLock { $0 }.map(\.path)) == [deviceTake.standardizedFileURL.path, driveTake.standardizedFileURL.path])
    }

    @Test("The Device's Take.json lists the stand-in before Stop writes the Drive's, so a Drive that hangs there can't leave it unlisted (#602)",
          arguments: Stop.all, [false, true])
    func standInIsListedBeforeTheDrive(stop: Stop, startedDuringTheTake: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let limit = stop.rate * 22 / 10, total = stop.rate * 25 / 10
        let recorder = recorder(stop) { FaultyStem($0, limit: limit, fails: true) }
        // Runs right after Stop has written every Take.json, and before Repair rewrites them.
        struct Written: Sendable {
            var device: Date?
            var drive: Date?
            var onDevice: TakeMetadata?
        }
        let written = Mutex(Written())
        let real = recorder.finishShowFiles, deviceTake = deviceTake, driveTake = driveTake
        recorder.finishShowFiles = { show, names, date, skipped in
            func changed(_ take: URL) -> Date? {
                (try? FileManager.default.attributesOfItem(atPath: take.appending(path: TakeMetadata.fileName).path))?[.modificationDate] as? Date
            }
            written.withLock {
                $0 = Written(device: changed(deviceTake), drive: changed(driveTake), onDevice: try? TakeMetadata.read(fromTakeFolder: deviceTake))
            }
            return real(show, names, date, skipped)
        }
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliver(limit, to: audio, recorder, block: 4_800, sample: counting())
        deliver(total - limit, from: limit, to: audio, block: 480, sample: counting())
        try await waitUntil { recorder.copies[.drive] == .interrupted }
        if startedDuringTheTake { await recorder.checkDestinations() }

        try await recorder.stopTake()
        await recorder.waitForRepair()

        let found = written.withLock { $0 }
        #expect(found.onDevice?.standIns?.first?.end == total, "the Device's Take.json lists the whole stand-in")
        let onDevice = try #require(found.device, "the Device has no Take.json")
        let onDrive = try #require(found.drive)
        #expect(onDevice < onDrive, "the Drive's Take.json was written first")
    }

    @Test("A Drive that fails while closing, with all its audio committed, needs no stand-in: nothing is left on the Device (#602)", arguments: Stop.all)
    func nothingToStandInForAtTheEnd(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let opened = Atomic<Bool>(false)
        let recorder = recorder(stop, standInStem: { opened.store(true, ordering: .relaxed); return $0 }, driveStem: { FaultyStem($0, closeFails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try recorder.getReady(audio)
        try recorder.startTake()
        // Two seconds exactly: the header commit comes at the very end.
        try await deliver(stop.rate * 2, to: audio, recorder, block: 4_800, sample: counting())

        try await recorder.stopTake()
        await recorder.waitForRepair()

        let wasOpened = opened.load(ordering: .relaxed)
        #expect(!wasOpened, "a stand-in was opened")
        let metadata = try TakeMetadata.read(fromTakeFolder: driveTake)
        #expect(metadata.standIns == nil)
        #expect(metadata.gaps.isEmpty)
        try expectWholeOnDrive(frames: stop.rate * 2)
    }

    @Test("A Take stopped before its first block has nothing to stand in for, though the Drive fails (#602)", arguments: Stop.all)
    func nothingToStandInForWithNoFirstBlock(stop: Stop) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let opened = Atomic<Bool>(false)
        let recorder = recorder(
            stop, preRollSeconds: 1, standInStem: { opened.store(true, ordering: .relaxed); return $0 },
            driveStem: { FaultyStem($0, closeFails: true) })
        let audio = FakeAudioDevice(inputChannelCount: 2, sampleRate: Double(stop.rate))
        try recorder.getReady(audio)
        deliver(stop.rate, to: audio, block: 4_800, sample: counting())
        try recorder.startTake()

        try await recorder.stopTake()
        await recorder.waitForRepair()

        let wasOpened = opened.load(ordering: .relaxed)
        #expect(!wasOpened, "a stand-in was opened")
        #expect(try TakeMetadata.read(fromTakeFolder: driveTake).standIns == nil)
        #expect(!FileManager.default.fileExists(atPath: deviceTake.path), "no Take folder on the Device")
    }
}
