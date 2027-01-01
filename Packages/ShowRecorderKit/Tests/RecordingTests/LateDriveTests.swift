import AudioIO
import BroadcastWave
import Destinations
import Foundation
@testable import Recording
@testable import TakeFile
import Testing

private let rates = [44_100, 48_000, 88_200, 96_000]

/// The phone died during a Take and its Drive wasn't there at the next launch. Once the Drive is back, its Copy gets the same
/// look the Device's got, and Repair fills what either lacks (#1503).
@MainActor
@Suite("Cut-off Take: the Drive comes back later")
struct LateDriveTests {
    let cut = CutOffTakeGapsTests()

    /// The Drive as the app finds it: connected or not, and pulled at the moment a Repair is about to start.
    final class Plug: @unchecked Sendable {
        private let lock = NSLock()
        private var connected = false, pullsAtRepair = false
        private let folder: URL
        private var away: URL { folder.deletingLastPathComponent().appending(path: "Drive away") }

        init(folder: URL) { self.folder = folder }

        var access: DriveAccess? { lock.withLock { connected ? DriveAccess(folder: folder) : nil } }

        func connect() {
            lock.withLock {
                try? FileManager.default.moveItem(at: away, to: folder)
                connected = true
            }
        }

        /// The next Repair finds the Drive gone.
        func pullAtNextRepair() { lock.withLock { pullsAtRepair = true } }

        /// Repair asks for a Destination's free space just before it starts.
        func freeSpace() -> Int64 {
            lock.withLock {
                if pullsAtRepair {
                    pullsAtRepair = false
                    connected = false
                    try? FileManager.default.moveItem(at: folder, to: away)
                }
                return .max
            }
        }
    }

    /// The app launched with the Drive as `plug` has it, once it has finished what it does at launch.
    func launch(_ plug: Plug) async -> Recorder {
        let recorder = Recorder(
            deviceFolder: cut.device, driveFolder: { plug.access }, now: { RecordingTakeTests.showDay }, freeSpace: { _ in plug.freeSpace() },
            destinationCheckInterval: nil)
        await recorder.waitForRepair()
        await recorder.recoverAbandonedCopies()
        await recorder.waitForRepair()
        return recorder
    }

    /// The Drive is plugged in while the app runs.
    func connect(_ plug: Plug, _ recorder: Recorder) async {
        plug.connect()
        recorder.driveMayHaveConnected()
        await recorder.waitForMoves()
        await recorder.waitForRepair()
    }

    func take(_ folder: URL?) throws -> TakeMetadata { try TakeMetadata.read(fromTakeFolder: try #require(folder)) }

    /// Every file of a Take folder: its bytes and when it was last written.
    func state(_ folder: URL?) throws -> [String: [AnyHashable]] {
        let folder = try #require(folder)
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).reduce(into: [:]) { files, name in
            let url = folder.appending(path: name)
            let written = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)
            files[name] = [AnyHashable(try Data(contentsOf: url)), AnyHashable(written)]
        }
    }

    @Test("A short Stem in either Copy is a Gap once the Drive is plugged in, and Repair fills it: mono and a stereo pair", arguments: rates, [DestinationKind.device, .drive])
    func pluggedInWhileRunning(rate: Int, short: DestinationKind) async throws {
        let end = rate / 2, channels = [2, 1, 1]
        let whole = [end, end, end], cutShort = [end / 3, end, end / 2]
        let (show, folders) = try cut.cutOffTake(
            rate: rate, device: short == .device ? cutShort : whole, drive: short == .drive ? cutShort : whole, channels: channels)
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        #expect(recorder.copies[.drive] == .missing)

        await connect(plug, recorder)

        #expect(recorder.copies[short] == .repaired)
        #expect(recorder.copies[short == .device ? .drive : .device] == .complete)
        for folder in folders.values {
            #expect(try take(folder).gaps == [.init(copy: short, start: end / 3, end: end)])
            #expect(try cut.isWhole(folder, frames: end, channels: channels))
        }
        #expect(CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) == .passed)
        #expect(FileManager.default.fileExists(atPath: cut.drive.appending(path: "\(show.name)/Report.html").path), "the Drive's report has the Take")
    }

    @Test("A Copy shorter than the other in every Stem is filled from it, whichever it is", arguments: rates, [DestinationKind.device, .drive])
    func shorterCopy(rate: Int, short: DestinationKind) async throws {
        let end = rate / 2, whole = [end, end], cutShort = [end / 2, end / 2]
        let (_, folders) = try cut.cutOffTake(rate: rate, device: short == .device ? cutShort : whole, drive: short == .drive ? cutShort : whole)
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        await connect(plug, recorder)
        #expect(recorder.copies[short] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: end, channels: [1, 1])) }
    }

    @Test("A Drive that is back only at a later launch is looked at then")
    func atALaterLaunch() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let plug = Plug(folder: cut.drive)
        _ = await launch(plug)
        _ = await launch(plug)
        plug.connect()
        let recorder = await launch(plug)
        #expect(recorder.copies[.drive] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
    }

    @Test("A Drive plugged in during a later Take is looked at once that Take has stopped, which keeps its place on the screen")
    func duringALaterTake() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        let audio = FakeAudioDevice(inputChannelCount: 1)
        try recorder.getReady(audio)
        recorder.recordTo = .device
        try recorder.startTake()
        audio.deliver([Array(repeating: 0.25, count: 480)])
        let before = try state(folders[.drive])
        await connect(plug, recorder)
        #expect(try state(folders[.drive]) == before, "nothing is touched during a Take")

        try await recorder.stopTake()
        await recorder.waitForMoves()
        await recorder.waitForRepair()

        #expect(try take(folders[.drive]).outcome(ofCopy: .drive) == .repaired)
        #expect(try cut.isWhole(try #require(folders[.drive]), frames: rate, channels: [1, 1]))
        #expect(recorder.copies[.drive] == .missing, "Take 2 has no Drive Copy")
    }

    @Test("A Show ended before the Drive is back is looked at too")
    func endedShow() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        try recorder.endShow()
        await connect(plug, recorder)
        #expect(try take(folders[.drive]).outcome(ofCopy: .drive) == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
    }

    @Test("Equal Stems in both Copies are complete, with no Gap, and a Take that is finished isn't written again")
    func equalStems() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate])
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        await connect(plug, recorder)
        for (kind, folder) in folders {
            #expect(try take(folder).gaps.isEmpty)
            #expect(try take(folder).outcome(ofCopy: kind) == .complete)
        }
        #expect(CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) == .passed)

        let before = try folders.mapValues { try state($0) }
        await connect(plug, recorder)
        _ = await launch(plug)
        #expect(try folders.mapValues { try state($0) } == before)
    }

    @Test("A Drive that never comes back changes nothing")
    func neverBack() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let onDrive = try state(folders[.drive])
        let plug = Plug(folder: cut.drive)
        _ = await launch(plug)
        let before = try state(folders[.device])
        let recorder = await launch(plug)
        recorder.driveMayHaveConnected()
        await recorder.waitForMoves()
        #expect(try state(folders[.device]) == before)
        #expect(try state(folders[.drive]) == onDrive)
        #expect(try take(folders[.device]).outcome(ofCopy: .device) == .complete)
    }

    @Test("A Stem that can't be read on the Drive is a Gap whose Repair failed; the Device's Copy stays as it is, and the Drive isn't tried again")
    func unreadableStem() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, nil])
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        await connect(plug, recorder)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(try take(folders[.device]).gaps == [.init(copy: .drive, start: 0, end: rate)])
        #expect(try cut.isWhole(try #require(folders[.device]), frames: rate, channels: [1, 1]))
        #expect(CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) != .passed)

        let before = try folders.mapValues { try state($0) }
        await connect(plug, recorder)
        #expect(try folders.mapValues { try state($0) } == before)
    }

    @Test("Another Drive's Take of the same Show name and number is left alone, at the first launch and later; the right Drive is still looked at")
    func anotherDrive() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let driveTake = try #require(folders[.drive])
        let right = try take(driveTake)
        var other = right
        other.startedAt = right.startedAt.addingTimeInterval(-60)
        try other.write(to: driveTake)
        let before = try state(driveTake)
        let plug = Plug(folder: cut.drive)
        plug.connect()
        let recorder = await launch(plug)
        await connect(plug, recorder)
        #expect(try state(driveTake) == before)
        #expect(try cut.isWhole(try #require(folders[.device]), frames: rate, channels: [1, 1]))

        try right.write(to: driveTake)
        await connect(plug, recorder)
        #expect(try take(driveTake).outcome(ofCopy: .drive) == .repaired)
        #expect(try cut.isWhole(driveTake, frames: rate, channels: [1, 1]))
    }

    /// Every file under `folder`, by its path there: its bytes and when it was last written.
    func files(under folder: URL) throws -> [String: [AnyHashable]] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).reduce(into: [:]) { files, path in
            let url = folder.appending(path: path)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { return }
            let written = try #require(attributes[.modificationDate] as? Date)
            files[path] = [AnyHashable(try Data(contentsOf: url)), AnyHashable(written)]
        }
    }

    /// Takes the Show's own Drive away, to the folder returned, and puts another Drive in its place: its Show has the same name
    /// but began a day earlier, with one Take, number `number`, and its own reports.
    func swapInAnotherDrive(_ show: Show, take number: Int) throws -> URL {
        let right = cut.root.appending(path: "Right Drive")
        try FileManager.default.moveItem(at: cut.drive, to: right)
        let other = cut.drive.appending(path: show.name)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let otherTake = other.appending(path: TakeMetadata.name(take: number))
        try FileManager.default.copyItem(at: right.appending(path: "\(show.name)/Take 01"), to: otherTake)
        let began = show.startedAt.addingTimeInterval(-86_400)
        var metadata = try take(otherTake)
        metadata.take = number
        metadata.startedAt = began
        try metadata.write(to: otherTake)
        let file = ShowFile(
            name: show.name, startedAt: began, endedAt: began.addingTimeInterval(3_600), venue: "Another room",
            lastTakeEndedAt: began.addingTimeInterval(60), driveCopyWritten: true, takes: number)
        try file.write(to: other)
        for name in ["Report.html", "Channels.csv", "\(show.name).RPP"] {
            try Data("another Show's \(name)".utf8).write(to: other.appending(path: name))
        }
        return right
    }

    @Test("Another Drive's Show of the same name is left as it was, whether or not it has a Take of the same number; the right Drive is still looked at (#1508)", arguments: [1, 2])
    func anotherDrivesShow(otherTake: Int) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let right = try swapInAnotherDrive(show, take: otherTake)
        let before = try files(under: cut.drive)
        let plug = Plug(folder: cut.drive)
        plug.connect()
        let recorder = await launch(plug)
        #expect(try files(under: cut.drive) == before)
        #expect(ShowFile.read(from: show.folder)?.lastTakeEndedAt == RecordingTakeTests.showDay.addingTimeInterval(1), "the Take is finished on the Device")

        try FileManager.default.moveItem(at: cut.drive, to: cut.root.appending(path: "Another Drive"))
        try FileManager.default.moveItem(at: right, to: cut.drive)
        await connect(plug, recorder)
        #expect(recorder.copies[.drive] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
    }

    @Test("A Drive only Take, with nothing on the Device, isn't taken for the Take of its number in another Drive's Show of the same name (#1508)")
    func anotherDrivesShowDriveOnly() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [], drive: [rate, rate / 2], channels: [1, 1])
        try FileManager.default.removeItem(at: try #require(folders[.device]).appending(path: "Take.json"))
        _ = try swapInAnotherDrive(show, take: 1)
        let before = try files(under: cut.drive)
        let plug = Plug(folder: cut.drive)
        plug.connect()
        _ = await launch(plug)
        #expect(try files(under: cut.drive) == before)
        let onDevice = try #require(ShowFile.read(from: show.folder))
        #expect(onDevice.lastTakeEndedAt == nil, "the Take still waits for its own Drive")
    }

    enum DriveShowFile: CaseIterable { case whole, missing, unreadable }

    @Test("The Show's own Drive gets its Show.json, report and Repair at launch, also when its Show.json is missing or can't be read (#1508)", arguments: DriveShowFile.allCases)
    func rightDrivesShowFile(state: DriveShowFile) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate / 2])
        let driveShow = cut.drive.appending(path: show.name), file = driveShow.appending(path: ShowFile.fileName)
        switch state {
        case .whole: break
        case .missing: try FileManager.default.removeItem(at: file)
        case .unreadable: try Data("{".utf8).write(to: file)
        }
        let plug = Plug(folder: cut.drive)
        plug.connect()
        let recorder = await launch(plug)
        #expect(recorder.copies[.drive] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
        let onDrive = try #require(ShowFile.read(from: driveShow))
        #expect(onDrive.lastTakeEndedAt == RecordingTakeTests.showDay.addingTimeInterval(1))
        #expect(onDrive == ShowFile.read(from: show.folder))
        #expect(FileManager.default.fileExists(atPath: driveShow.appending(path: "Report.html").path))
    }

    @Test("A Drive pulled again before its Repair is done is finished at the next connection", arguments: [DestinationKind.device, .drive])
    func pulledAgain(short: DestinationKind) async throws {
        let rate = 48_000
        let whole = [rate, rate], cutShort = [rate, rate / 2]
        let (show, folders) = try cut.cutOffTake(rate: rate, device: short == .device ? cutShort : whole, drive: short == .drive ? cutShort : whole)
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        plug.pullAtNextRepair()
        await connect(plug, recorder)
        #expect(recorder.copies[short] == .repairFailed)

        await connect(plug, recorder)
        #expect(recorder.copies[short] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
        #expect(CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) == .passed)
    }

    @Test("Finishing a Repair that had filled part of the Device's short Stem still doesn't write over what its other Stems hold: the Drive may hold zeros there")
    func pulledPartwayKeepsTheDevicesAudio() async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate, rate])
        let device = try #require(folders[.device])
        // A Drive that lost power: the first Stem is as long as the Take, but its end was never written.
        let torn = try StemWriter.reopen(url: try #require(folders[.drive]).appending(path: cut.stemFile(0)))
        try [Float](repeating: 0, count: rate / 4).withUnsafeBufferPointer { try torn.overwrite($0, atFrame: UInt64(rate * 3 / 4)) }
        try torn.finalize()
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        plug.pullAtNextRepair()
        await connect(plug, recorder)
        // As far as that Repair had got when the Drive went.
        let partly = try StemWriter.reopen(url: device.appending(path: cut.stemFile(1)))
        try cut.samples(rate / 2..<rate * 3 / 4, stem: 1).withUnsafeBufferPointer { try partly.append($0) }
        try partly.finalize()

        await connect(plug, recorder)
        #expect(recorder.copies[.device] == .repaired)
        #expect(try cut.isWhole(device, frames: rate, channels: [1, 1]))
    }

    @Test("Silence inside a longer Stem's audio on the Device is never filled: the Drive may hold stale data there", arguments: [false, true])
    func gatedSilenceIsKept(late: Bool) async throws {
        let rate = 48_000, end = rate * 10, gated = rate * 4..<rate * 8
        // Channel 2 stopped at 2 s. Channel 1 was silent from 4 to 8 s, where the Drive holds something else.
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [end, rate * 2], drive: [end, end])
        let device = try #require(folders[.device]), stem = device.appending(path: cut.stemFile(0))
        let writer = try StemWriter.reopen(url: stem)
        try [Float](repeating: 0, count: gated.count).withUnsafeBufferPointer { try writer.overwrite($0, atFrame: UInt64(gated.lowerBound)) }
        try writer.finalize()
        let before = try StemWriter.readSamples(url: stem, frames: 0..<end)
        let plug = Plug(folder: cut.drive)
        if !late { plug.connect() }
        let recorder = await launch(plug)
        if late { await connect(plug, recorder) }

        #expect(try take(device).gaps == [.init(copy: .device, start: rate * 2, end: end)])
        let after = try StemWriter.readSamples(url: stem, frames: 0..<end)
        #expect(after[gated].allSatisfy { $0 == 0 }, "the Drive's data was written over the silence")
        let isUnchanged = after == before
        #expect(isUnchanged)
        #expect(CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) != .passed)
    }

    @Test("Drive only: the Drive's Copy is filled from the stand-in, short Stem and all, and the stand-in stays on the Device", arguments: rates)
    func driveOnlyStandIn(rate: Int) async throws {
        // The Drive was lost at half of the Take; the stand-in begins before that, at a quarter.
        let end = rate / 2, start = end / 4
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [0, 0], drive: [end / 2, end / 3])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        var metadata = try take(device)
        metadata.driveOnly = true
        metadata.standIns = [.init(start: start, end: start)]
        try metadata.write(to: device)
        let standIn = device.appending(path: "Stand-in \(start)")
        try FileManager.default.createDirectory(at: standIn, withIntermediateDirectories: true)
        for stem in 0..<2 {
            try FileManager.default.removeItem(at: device.appending(path: cut.stemFile(stem)))
            let info = StemWriter.Info(
                sampleRate: rate, description: "", originator: "ShowRecorder", timeReference: UInt64(start), originationDate: RecordingTakeTests.showDay)
            let writer = try StemWriter.open(url: standIn.appending(path: cut.stemFile(stem)), info: info, resumingAt: nil)
            try cut.samples(start..<end, stem: stem).withUnsafeBufferPointer { try writer.append($0) }
            try writer.commitHeader()
        }
        let plug = Plug(folder: cut.drive)
        let recorder = await launch(plug)
        await connect(plug, recorder)

        #expect(try cut.isWhole(drive, frames: end, channels: [1, 1]))
        #expect(try take(drive).gaps == [.init(copy: .drive, start: end / 3, end: end)])
        #expect(try take(drive).outcome(ofCopy: .drive) == .repaired)
        #expect(FileManager.default.fileExists(atPath: standIn.appending(path: cut.stemFile(0)).path))
        #expect(CopyCheck.verifyStandIn(deviceTake: device, driveTake: drive) == .passed)
    }
}
