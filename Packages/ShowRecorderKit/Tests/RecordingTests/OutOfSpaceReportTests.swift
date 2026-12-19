import AudioIO
import BroadcastWave
import Destinations
import Foundation
@testable import Recording
import Telemetry
import Testing

/// A write that ran out of space (NSCocoaErrorDomain 640) is reported with both free-space figures on its Destination's
/// volume, so a report like GlitchTip SHOWRECORDER-3 shows whether the purgeable space in the "important" figure was the
/// cause (#992). Only the two byte counts and the Destination kind: no path, no folder name.
@MainActor
@Suite("Out-of-space reports")
struct OutOfSpaceReportTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "OutOfSpaceReportTests-\(UUID().uuidString)")
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }

    nonisolated static let both = VolumeFreeSpace(importantBytes: 1_234, availableBytes: 5_678)

    /// Where `readFreeSpace` was asked, from whatever thread asked it.
    final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var _urls: [URL] = []
        var urls: [URL] { lock.withLock { _urls } }
        func add(_ url: URL) { lock.withLock { _urls.append(url) } }
    }

    // MARK: - Repair

    @Test("A Stem Repair couldn't fill for lack of space carries both figures on the Copy it was writing")
    func repairOutOfSpaceCarriesBothFigures() {
        let target = root.appending(path: "Drive/Take 01")
        var reads: [URL] = []
        var reported: [(TelemetryFailure, OutOfSpaceDetail?)] = []

        TakeRepair.reportStemFailure(
            CocoaError(.fileWriteOutOfSpace), writing: .init(kind: .drive, folder: target),
            readFreeSpace: { url in
                reads.append(url)
                return Self.both
            },
            to: { reported.append(($0, $1)) })

        #expect(reported.count == 1)
        #expect(reported.first?.0.area == .repair)
        #expect(reported.first?.0.code == 640)
        #expect(reported.first?.1 == OutOfSpaceDetail(destination: .drive, free: Self.both))
        #expect(reads == [target])
    }

    @Test("A Stem Repair couldn't fill for another reason carries no figures, and reads none")
    func repairOtherFailureCarriesNone() {
        var reads = 0
        var details: [OutOfSpaceDetail?] = []
        let errors: [any Error] = [
            CocoaError(.fileWriteNoPermission), NSError(domain: NSPOSIXErrorDomain, code: 640), NSError(domain: NSPOSIXErrorDomain, code: 28),
        ]

        for error in errors {
            TakeRepair.reportStemFailure(
                error, writing: .init(kind: .device, folder: root),
                readFreeSpace: { _ in
                    reads += 1
                    return Self.both
                },
                to: { details.append($1) })
        }

        #expect(details == [nil, nil, nil])
        #expect(reads == 0)
    }

    // MARK: - Recording

    /// Records a one-Channel Take whose Drive Stem fails after 480 frames with `error`, and returns what was reported.
    private func recordFailingDrive(
        error: any Error, reads: Reads
    ) async throws -> [(failure: TelemetryFailure, detail: OutOfSpaceDetail?)] {
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let drive = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay },
            readFreeSpace: { url in
                reads.add(url)
                return Self.both
            },
            makeStem: { url, info, resume in
                let writer = try StemWriter.open(url: url, info: info, resumingAt: resume)
                return url.path.hasPrefix(drive.resolvingSymlinksInPath().path) || url.path.hasPrefix(drive.path)
                    ? FailingStem(writer, healthyFrames: 480, error: error) : writer
            },
            destinationCheckInterval: nil)
        var reported: [(failure: TelemetryFailure, detail: OutOfSpaceDetail?)] = []
        recorder.reportFailure = { reported.append(($0, $1)) }
        let audio = FakeAudioDevice(inputChannelCount: 1)
        try recorder.getReady(audio)
        try recorder.startTake()
        try await deliverBlocks(10, to: audio, recorder, sample: counting())
        try await waitUntil { recorder.copies[.drive] == .interrupted }
        try await waitUntil { !reported.isEmpty }
        try await recorder.stopTake()
        return reported
    }

    @Test("A Drive write that ran out of space carries both figures on the Drive's volume")
    func driveWriteOutOfSpaceCarriesBothFigures() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let reads = Reads()

        let reported = try await recordFailingDrive(error: CocoaError(.fileWriteOutOfSpace), reads: reads)

        #expect(reported.map(\.failure.area) == [.driveWrite])
        #expect(reported.map(\.failure.code) == [640])
        #expect(reported.map(\.detail) == [OutOfSpaceDetail(destination: .drive, free: Self.both)])
        // Read where the Drive Copy was being written, never on the Device.
        #expect(!reads.urls.isEmpty)
        let drivePaths = [drive.path, drive.resolvingSymlinksInPath().path]
        #expect(reads.urls.allSatisfy { url in drivePaths.contains { url.path.hasPrefix($0) } })
    }

    @Test("A Drive write that failed for another reason carries no figures, and reads none")
    func driveWriteOtherFailureCarriesNone() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let reads = Reads()

        let reported = try await recordFailingDrive(error: FailingStem.Failure(), reads: reads)

        #expect(reported.map(\.failure.area) == [.driveWrite])
        #expect(reported.map(\.detail) == [nil])
        #expect(reads.urls.isEmpty)
    }

    // MARK: - What is sent

    @Test("The report's tags are the Destination kind and both figures in bytes")
    func tagsCarryBothFigures() {
        let detail = OutOfSpaceDetail(destination: .device, free: Self.both)
        #expect(detail.tags == ["destination": "device", "free_bytes_important": "1234", "free_bytes_available": "5678"])
    }

    @Test("A figure the volume doesn't report is left out, not sent as 0")
    func missingFigureIsLeftOut() {
        let noImportant = OutOfSpaceDetail(destination: .drive, free: .init(importantBytes: nil, availableBytes: 5_678))
        let noAvailable = OutOfSpaceDetail(destination: .drive, free: .init(importantBytes: 1_234, availableBytes: nil))
        let neither = OutOfSpaceDetail(destination: .device, free: .init(importantBytes: nil, availableBytes: nil))

        #expect(noImportant.tags == ["destination": "drive", "free_bytes_available": "5678"])
        #expect(noAvailable.tags == ["destination": "drive", "free_bytes_important": "1234"])
        #expect(neither.tags == ["destination": "device"])
    }

    @Test("Only NSCocoaErrorDomain 640 counts as out of space")
    func onlyCocoa640IsOutOfSpace() {
        #expect(OutOfSpaceDetail.isOutOfSpace(CocoaError(.fileWriteOutOfSpace)))
        #expect(OutOfSpaceDetail.isOutOfSpace(NSError(domain: NSCocoaErrorDomain, code: 640)))
        #expect(!OutOfSpaceDetail.isOutOfSpace(NSError(domain: NSPOSIXErrorDomain, code: 640)))
        #expect(!OutOfSpaceDetail.isOutOfSpace(CocoaError(.fileWriteNoPermission)))
        #expect(!OutOfSpaceDetail.isOutOfSpace(FailingStem.Failure()))
    }
}
