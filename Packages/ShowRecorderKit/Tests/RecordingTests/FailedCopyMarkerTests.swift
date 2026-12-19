import AudioIO
import BroadcastWave
import Destinations
import Foundation
@testable import Recording
import TakeFile
import Telemetry
import Testing

/// A Drive Copy whose write failed is marked in Take.json like one Stop gave up on, so the next time the Drive is seen,
/// recovery reads what its Stems really hold and records any shortfall below the committed count as a Gap (#854).
/// Like a Copy Stop gave up on, recovery trusts the file's length (`CutOffTake.finishStem`), not only the last header commit.
@MainActor
@Suite("Failed Drive Copy marker")
struct FailedCopyMarkerTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "FailedCopyMarkerTests-\(UUID().uuidString)")
    let show = "2026-10-06 Show"
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }

    /// A Take of 4,800 frames whose Drive Stem (or, with `failing: .device`, the Device's) fails after 480.
    private func recordTakeWithFailingDrive(failing: DestinationKind = .drive) async throws {
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let drive = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay },
            makeStem: { url, info, resume in
                let writer = try StemWriter.open(url: url, info: info, resumingAt: resume)
                return url.path.hasPrefix(drive.path) == (failing == .drive) ? FailingStem(writer, healthyFrames: 480) : writer
            },
            destinationCheckInterval: nil)
        let audio = FakeAudioDevice(inputChannelCount: 1)
        try recorder.getReady(audio)
        try recorder.startTake()
        audio.deliver([Array(repeating: 0.25, count: 4_800)])
        try await Task.sleep(for: .milliseconds(100))
        try await recorder.stopTake()
        await recorder.waitForRepair()
    }

    @Test("A Drive Copy whose write failed is reported as a drive_write failure, for crash reports (#1026)")
    func failedDriveWriteIsReported() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let drive = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay },
            makeStem: { url, info, resume in
                let writer = try StemWriter.open(url: url, info: info, resumingAt: resume)
                return url.path.hasPrefix(drive.resolvingSymlinksInPath().path) || url.path.hasPrefix(drive.path)
                    ? FailingStem(writer, healthyFrames: 480) : writer
            },
            destinationCheckInterval: nil)
        var reported: [TelemetryFailure] = []
        recorder.reportFailure = { failure, _ in reported.append(failure) }
        let audio = FakeAudioDevice(inputChannelCount: 1)
        try recorder.getReady(audio)
        try recorder.startTake()
        // A write failure mid-Take, as in GapTests: blocks, then the Drive's writer gives up.
        try await deliverBlocks(10, to: audio, recorder, sample: counting())
        try await waitUntil { recorder.copies[.drive] == .interrupted }
        try await waitUntil { !reported.isEmpty }
        try await recorder.stopTake()

        #expect(reported.map(\.area) == [.driveWrite])
    }

    @Test("A Drive Copy whose write failed is marked in the Device's Take.json")
    func failedCopyIsMarked() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await recordTakeWithFailingDrive()
        #expect(try TakeMetadata.read(fromTakeFolder: device.appending(path: "\(show)/Take 01")).abandonedCopies == [.drive])
    }

    @Test("When the Drive is seen again with a Stem shorter than the committed count, the Gap starts at the file's real end")
    func recoveryClosesTheShortfall() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await recordTakeWithFailingDrive()
        let driveTake = drive.appending(path: "\(show)/Take 01")
        let stem = driveTake.appending(path: try TakeMetadata.read(fromTakeFolder: driveTake).usbChannels[0].stemFile)
        let before = try StemFile.inspect(stem).framesOnDisk
        // Stop confirmed everything but the last 100 frames; the cut below goes further than that.
        try rewriteDriveGap(start: Int(before) - 100)
        // The Drive's own cache never reached the medium: the file ends before what was committed.
        let handle = try FileHandle(forWritingTo: stem)
        try handle.truncate(atOffset: try handle.seekToEnd() - 600)
        try handle.close()
        let real = try StemFile.inspect(stem).framesOnDisk
        #expect(real < before)

        _ = AbandonedCopyRecovery.finish(deviceShow: device.appending(path: show), driveShow: drive.appending(path: show))

        let metadata = try TakeMetadata.read(fromTakeFolder: device.appending(path: "\(show)/Take 01"))
        #expect(metadata.abandonedCopies == nil)
        #expect(!metadata.repairs.contains { $0.copy == .drive }, "a repair of a Stem that turned out short is stale")
        #expect(metadata.gaps.contains { $0.copy == .drive && $0.start == Int(real) }, "the Gap starts at the real end: \(metadata.gaps)")
    }

    @Test("A Device Copy that failed isn't marked, and a Take that finished normally has no marker")
    func onlyAFailedDriveIsMarked() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await recordTakeWithFailingDrive(failing: .device)
        #expect(try TakeMetadata.read(fromTakeFolder: device.appending(path: "\(show)/Take 01")).abandonedCopies == nil)
    }

    @Test("A Stem that isn't shorter than the committed count: recovery clears the marker and leaves the Drive's Gaps as they were")
    func nothingMissingChangesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await recordTakeWithFailingDrive()
        let take = device.appending(path: "\(show)/Take 01")
        let gapsBefore = try TakeMetadata.read(fromTakeFolder: take).gaps.filter { $0.copy == .drive }

        _ = AbandonedCopyRecovery.finish(deviceShow: device.appending(path: show), driveShow: drive.appending(path: show))

        let after = try TakeMetadata.read(fromTakeFolder: take)
        #expect(after.abandonedCopies == nil)
        #expect(after.repairs.contains { $0.copy == .drive }, "what Repair did stays on the record")
        #expect(after.gaps.filter { $0.copy == .drive } == gapsBefore, "\(gapsBefore) -> \(after.gaps)")
    }

    /// The Device's Take.json as Stop wrote it, but with the Drive's tail starting at `start` (the last confirmed commit), and
    /// no repairs: a Drive that was gone when the Take ended.
    private func rewriteDriveGap(start: Int) throws {
        let take = device.appending(path: "\(show)/Take 01")
        var metadata = try TakeMetadata.read(fromTakeFolder: take)
        metadata.gaps = metadata.gaps.filter { $0.copy != .drive } + [.init(copy: .drive, start: start, end: 4_800)]
        metadata.repairs.removeAll { $0.copy == .drive }
        try metadata.write(to: take)
    }

    @Test("A failed Copy whose file is longer than what Stop confirmed: the tail starts at the confirmed length")
    func failedCopyTailLongerThanTheCommit() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await recordTakeWithFailingDrive()   // the Drive's Stem is whole (Repair filled it), 4,800 frames
        try rewriteDriveGap(start: 1_000)

        _ = AbandonedCopyRecovery.finish(deviceShow: device.appending(path: show), driveShow: drive.appending(path: show))

        let metadata = try TakeMetadata.read(fromTakeFolder: device.appending(path: "\(show)/Take 01"))
        #expect(metadata.gaps.filter { $0.copy == .drive } == [.init(copy: .drive, start: 1_000, end: 4_800)])
    }
}
