import BroadcastWave
import Destinations
import Foundation
@testable import Recording
@testable import TakeFile
import Testing

private let rates = [44_100, 48_000, 88_200, 96_000]

/// The most one write gives a Stem before the next one gets its turn.
private let block = 4_096

/// An app killed between two writes leaves some Stems one write longer in one Copy than in the other. Both Copies end the
/// same, so the check before deleting the Device's Copy can pass (#1505).
@MainActor
@Suite("Cut-off Take: the last write is in one Copy only")
struct LastWriteDiffersTests {
    let base = DifferentStemsShortTests()
    var cut: CutOffTakeGapsTests { base.cut }

    /// Each Stem's length in frames in each Copy, from a Take whose Stems all reached `end`.
    struct Lengths: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var channels = [1, 1]
        var device: @Sendable (_ end: Int) -> [Int]
        var drive: @Sendable (_ end: Int) -> [Int]

        static let noGap: [Lengths] = [
            .init(testDescription: "longer on the Device", device: { [$0 + block, $0] }, drive: { [$0, $0] }),
            .init(testDescription: "longer on the Drive", device: { [$0, $0] }, drive: { [$0 + block, $0] }),
            .init(testDescription: "some of each, by part of a write", device: { [$0 + 100, $0] }, drive: { [$0, $0 + block] }),
            .init(testDescription: "a stereo pair longer on the Device", channels: [2, 1, 1], device: { [$0 + block, $0, $0] }, drive: { [$0, $0, $0] }),
            .init(testDescription: "a stereo pair longer on the Drive, a mono Stem on the Device", channels: [2, 1, 1],
                  device: { [$0, $0 + block, $0] }, drive: { [$0 + block, $0, $0] }),
        ]
        static let deviceGap: [Lengths] = [
            .init(testDescription: "the Device behind, longer on the Drive", device: { [$0 / 2, $0 / 2] }, drive: { [$0 + block, $0] }),
            .init(testDescription: "a Device Stem short, another longer", device: { [$0 + block, $0 / 2] }, drive: { [$0, $0] }),
            .init(testDescription: "a Device Stem short, some longer in each", channels: [2, 1, 1],
                  device: { [$0, $0 + block, $0 / 3] }, drive: { [$0 + block, $0, $0] }),
        ]
        static let driveGap: [Lengths] = [
            .init(testDescription: "the Drive behind, longer on the Device", device: { [$0 + block, $0] }, drive: { [$0 / 2, $0 / 2] }),
            .init(testDescription: "a Drive Stem short, another longer", device: { [$0, $0] }, drive: { [$0 + block, $0 / 2] }),
            .init(testDescription: "a Drive's stereo pair short, some longer in each", channels: [2, 1, 1],
                  device: { [$0 + block, $0, $0] }, drive: { [$0 / 3, $0 + block, $0] }),
        ]
    }

    func frames(_ folder: URL, _ stem: Int) throws -> Int { Int(try StemFile.inspect(folder.appending(path: cut.stemFile(stem))).frameCount) }

    func audio(_ folder: URL, _ stem: Int) throws -> [Float] {
        try StemWriter.readSamples(url: folder.appending(path: cut.stemFile(stem)), frames: 0..<frames(folder, stem))
    }

    /// Both Copies hold all that either held of each Stem, then at most one write of silence, and are the same.
    func expectSame(_ folders: [DestinationKind: URL], _ lengths: Lengths, end: Int) throws {
        for (stem, held) in zip(lengths.device(end), lengths.drive(end)).map(max).enumerated() {
            for folder in folders.values {
                let audio = try audio(folder, stem), channels = lengths.channels[stem]
                let keepsAudio = Array(audio.prefix(held * channels)) == cut.samples(0..<held, stem: stem, channels: channels)
                #expect(keepsAudio, "Stem \(stem + 1) lacks audio one of the Copies held")
                #expect(audio.dropFirst(held * channels).allSatisfy { $0 == 0 })
                #expect(audio.count <= (end + block) * channels)
            }
            let same = try audio(#require(folders[.device]), stem) == audio(#require(folders[.drive]), stem)
            #expect(same, "Stem \(stem + 1) isn't the same in both Copies")
        }
    }

    func outcome(_ folders: [DestinationKind: URL], _ copy: DestinationKind) throws -> CopyOutcome {
        try base.late.take(folders[copy]).outcome(ofCopy: copy)
    }

    func run(_ lengths: Lengths, rate: Int, late: Bool, device: CopyOutcome, drive: CopyOutcome) async throws {
        let end = rate / 4
        let (show, folders) = try cut.cutOffTake(rate: rate, device: lengths.device(end), drive: lengths.drive(end), channels: lengths.channels)
        _ = await base.repair(late: late)
        try expectSame(folders, lengths, end: end)
        #expect(try outcome(folders, .device) == device)
        #expect(try outcome(folders, .drive) == drive)
        #expect(base.check(show) == .passed)
    }

    // MARK: - Both Copies end the same

    @Test("No Gap: both Copies are complete, the same, and pass the check", arguments: rates, [false, true])
    func noGap(rate: Int, late: Bool) async throws {
        for lengths in Lengths.noGap { try await LastWriteDiffersTests().run(lengths, rate: rate, late: late, device: .complete, drive: .complete) }
    }

    @Test("A Gap in the Device's Copy: it is Repaired, both are the same, and pass the check", arguments: rates, [false, true])
    func deviceGap(rate: Int, late: Bool) async throws {
        for lengths in Lengths.deviceGap { try await LastWriteDiffersTests().run(lengths, rate: rate, late: late, device: .repaired, drive: .complete) }
    }

    @Test("A Gap in the Drive's Copy: it is Repaired, both are the same, and pass the check", arguments: rates, [false, true])
    func driveGap(rate: Int, late: Bool) async throws {
        for lengths in Lengths.driveGap { try await LastWriteDiffersTests().run(lengths, rate: rate, late: late, device: .complete, drive: .repaired) }
    }

    @Test("A muted channel makes no difference", arguments: [DestinationKind.device, .drive])
    func mutedChannel(longer: DestinationKind) async throws {
        let end = 12_000, long = [end + block, end], short = [end, end]
        let (show, folders) = try cut.cutOffTake(rate: 48_000, device: longer == .device ? long : short, drive: longer == .drive ? long : short)
        for (kind, folder) in folders { try base.write(base.silence(kind == longer ? end + block : end), at: 0, of: folder, stem: 0) }
        _ = await base.repair(late: false)
        for kind in DestinationKind.allCases { #expect(try outcome(folders, kind) == .complete) }
        #expect(base.check(show) == .passed)
    }

    // MARK: - The check stays strict

    @Test("Copies that hold different audio still fail the check, and neither one's audio is written over", arguments: [false, true])
    func differentAudio(late: Bool) async throws {
        let end = 12_000
        for stem in 0..<2 {
            let test = LastWriteDiffersTests()
            let (show, folders) = try test.cut.cutOffTake(rate: 48_000, device: [end + block, end], drive: [end, end])
            let device = try #require(folders[.device]), drive = try #require(folders[.drive])
            try test.base.write([0.5], at: end / 2, of: drive, stem: stem)
            let before = try [test.audio(device, stem), test.audio(drive, stem)]
            _ = await test.base.repair(late: late)
            let kept = try test.audio(device, stem) == before[0] && Array(test.audio(drive, stem).prefix(end)) == before[1]
            #expect(kept)
            #expect(test.base.check(show) != .passed)
        }
    }

    // MARK: - A Drive that can't be written

    @Test("A Drive's Stem that can't be written stays as it is, and the check still refuses")
    func unwritableStem() async throws {
        let end = 12_000
        let (show, folders) = try cut.cutOffTake(rate: 48_000, device: [end + block, end], drive: [end, end])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: drive.appending(path: cut.stemFile(0)).path)
        _ = await base.repair(late: false)
        #expect(try cut.isWhole(drive, frames: end, channels: [1, 1]))
        #expect(try cut.isWhole(device, frames: end + block, channels: [1]))
        #expect(base.check(show) != .passed)
    }

    @Test("A Drive too full for Repair is left as it is, and the check still refuses")
    func fullDrive() async throws {
        let end = 12_000, driveFolder = cut.drive
        let (show, folders) = try cut.cutOffTake(rate: 48_000, device: [end + block, end / 2], drive: [end, end])
        let recorder = Recorder(
            deviceFolder: cut.device, driveFolder: { DriveAccess(folder: driveFolder) }, now: { RecordingTakeTests.showDay },
            freeSpace: { $0.path.hasPrefix(driveFolder.path) ? 0 : .max }, destinationCheckInterval: nil)
        await recorder.waitForRepair()
        #expect(recorder.copies[.device] == .repaired)
        #expect(try cut.isWhole(try #require(folders[.drive]), frames: end, channels: [1, 1]))
        #expect(base.check(show) != .passed)
    }

    /// Whether the `Take.json` in `folder` can be replaced; its Stems can be written either way.
    nonisolated func allowTakeJson(_ allowed: Bool, in folder: URL) throws {
        let json = folder.appending(path: TakeMetadata.fileName).path
        try FileManager.default.setAttributes([.posixPermissions: allowed ? 0o644 : 0o444], ofItemAtPath: json)
        try FileManager.default.setAttributes([.posixPermissions: allowed ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    @Test("While the Device's Take.json still says the Take is to be looked at again, the last write is left as it was")
    func deviceResultNotWritten() async throws {
        let end = 12_000
        let (show, folders) = try cut.cutOffTake(rate: 48_000, device: [end + block, end / 2], drive: [end, end])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        let found = try #require(CutOffTake.finish(deviceShow: show.folder, driveShow: show.driveFolder, lastTakeEndedAt: nil))
        let repair = TakeRepair(freeSpace: { _ in .max }, run: { copies, metadata, skip in
            let repairs = TakeRepair.fill(copies: copies, metadata: metadata, skip: skip)
            try? self.allowTakeJson(false, in: device)
            return repairs
        })
        repair.enqueue(found.metadata, folders: found.folders, holding: nil, keepsStandIns: true)
        await repair.wait()
        try allowTakeJson(true, in: device)
        #expect(try CutOffTake.isMarked(base.late.take(device)))
        #expect(try cut.isWhole(drive, frames: end, channels: [1, 1]))
    }

    @Test("Only a write is evened out: Stems further apart are left as they are")
    func moreThanAWrite() throws {
        let end = 12_000
        let (_, folders) = try cut.cutOffTake(rate: 48_000, device: [end + block + 1, end], drive: [end, end + block])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        CutOffTake.evenLastWrite(of: try base.late.take(device), in: [device, drive])
        #expect(try [frames(device, 0), frames(drive, 0)] == [end + block + 1, end])
        #expect(try [frames(device, 1), frames(drive, 1)] == [end + block, end + block])
    }

    @Test("A Repair whose result the Drive didn't take is done again, and still never writes over the Device's audio")
    func resultNotWritten() async throws {
        let end = 24_000
        let (show, folders) = try cut.cutOffTake(rate: 48_000, device: [end + block, end / 2], drive: [end, end + block])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        // A Drive that lost power: the end of its first Stem was never written.
        try base.write(base.silence(end / 4), at: end * 3 / 4, of: drive, stem: 0)
        try allowTakeJson(false, in: drive)
        let plug = LateDriveTests.Plug(folder: cut.drive)
        plug.connect()
        let recorder = await base.late.launch(plug)
        #expect(try CutOffTake.isMarked(base.late.take(device)), "it waits to be done again")
        try allowTakeJson(true, in: drive)
        await base.late.connect(plug, recorder)

        #expect(try outcome(folders, .device) == .repaired)
        #expect(try cut.isWhole(device, frames: end + block, channels: [1, 1]))
        #expect(base.check(show) != .passed, "the Drive's first Stem has zeros where the Device has audio")
    }
}
