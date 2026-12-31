import BroadcastWave
import Destinations
import Foundation
@testable import Recording
@testable import TakeFile
import Testing

private let rates = [44_100, 48_000, 88_200, 96_000]

/// A cut-off Take can lack different Stems in each Copy. Repair fills each from the other, and says "Repaired" when both are
/// whole; what neither Copy has is still "Repair failed" (#1504).
@MainActor
@Suite("Cut-off Take: different Stems short in each Copy")
struct DifferentStemsShortTests {
    let late = LateDriveTests()
    var cut: CutOffTakeGapsTests { late.cut }

    /// Writes over the frames of a Stem that are there and appends the rest, as a Repair does.
    func write(_ audio: [Float], at frame: Int, of folder: URL, stem: Int) throws {
        let url = folder.appending(path: cut.stemFile(stem))
        let there = min(max(Int(try StemFile.inspect(url).framesOnDisk) - frame, 0), audio.count)
        let writer = try StemWriter.reopen(url: url)
        if there > 0 { try Array(audio[..<there]).withUnsafeBufferPointer { try writer.overwrite($0, atFrame: UInt64(frame)) } }
        if there < audio.count { try Array(audio[there...]).withUnsafeBufferPointer { try writer.append($0) } }
        try writer.finalize()
    }

    func silence(_ frames: Int) -> [Float] { [Float](repeating: 0, count: frames) }

    func check(_ show: Show) -> CopyCheck.Result { CopyCheck.verify(show: show.name, device: cut.device, drive: cut.drive) }

    /// The next launch with the Drive there, or a launch without it and the Drive plugged in after.
    func repair(late isLate: Bool) async -> Recorder {
        let plug = LateDriveTests.Plug(folder: cut.drive)
        if !isLate { plug.connect() }
        let recorder = await late.launch(plug)
        if isLate { await late.connect(plug, recorder) }
        return recorder
    }

    /// The Drive is pulled during a Repair, which had done `before` by then, and comes back.
    func repairCutShort(_ before: () throws -> Void) async throws -> Recorder {
        let plug = LateDriveTests.Plug(folder: cut.drive)
        let recorder = await late.launch(plug)
        plug.pullAtNextRepair()
        await late.connect(plug, recorder)
        plug.connect()
        try before()
        await late.connect(plug, recorder)
        return recorder
    }

    // MARK: - Repaired

    @Test("Each Copy has the Stems the other lacks: both end whole, say Repaired and pass the Drive check, mono and a stereo pair",
          arguments: rates, [false, true])
    func eachHasWhatTheOtherLacks(rate: Int, late isLate: Bool) async throws {
        let end = rate / 2
        for (channels, device, drive) in [
            ([1, 1], [end, end / 3], [end / 2, end]),
            ([2, 1, 1], [end / 3, end, end], [end, end / 2, end / 4]),
            ([2, 1, 1], [end, end / 2, 0], [end / 3, end, end]),
        ] {
            let test = DifferentStemsShortTests()
            let (show, folders) = try test.cut.cutOffTake(rate: rate, device: device, drive: drive, channels: channels)
            let recorder = await test.repair(late: isLate)
            #expect(recorder.copies[.device] == .repaired)
            #expect(recorder.copies[.drive] == .repaired)
            for folder in folders.values {
                #expect(try test.cut.isWhole(folder, frames: end, channels: channels))
                #expect(try test.late.take(folder).gaps.map(\.end) == [end, end], "both Gaps stay on the record")
            }
            #expect(test.check(show) == .passed)
        }
    }

    /// How far a Repair had got when the Drive was pulled.
    enum Progress: CaseIterable, Sendable { case nothing, partOfTheDevice, theDevice, both }

    @Test("A Repair cut short and run again says Repaired once both Copies are whole", arguments: Progress.allCases)
    func cutShort(_ progress: Progress) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate / 2, rate])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        let recorder = try await repairCutShort {
            let filled = progress == .nothing ? rate / 2 : progress == .partOfTheDevice ? rate * 3 / 4 : rate
            try write(cut.samples(rate / 2..<filled, stem: 1), at: rate / 2, of: device, stem: 1)
            if progress == .both { try write(cut.samples(rate / 2..<rate, stem: 0), at: rate / 2, of: drive, stem: 0) }
        }
        #expect(recorder.copies[.device] == .repaired)
        #expect(recorder.copies[.drive] == .repaired)
        for folder in folders.values { #expect(try cut.isWhole(folder, frames: rate, channels: [1, 1])) }
        #expect(check(show) == .passed)
    }

    // MARK: - Still Repair failed

    @Test("A Stem short in both Copies is lost audio, though the others were filled: both say Repair failed, down to one frame",
          arguments: rates, [false, true])
    func oneStemShortInBoth(rate: Int, late isLate: Bool) async throws {
        let end = rate / 2
        for reached in [end / 2, end - 1] {
            let test = DifferentStemsShortTests()
            let (_, folders) = try test.cut.cutOffTake(rate: rate, device: [end, end / 2, end / 3], drive: [end / 2, end, reached])
            let recorder = await test.repair(late: isLate)
            #expect(recorder.copies[.device] == .repairFailed)
            #expect(recorder.copies[.drive] == .repairFailed)
            for folder in folders.values { #expect(try test.cut.isWhole(folder, frames: end, channels: [1, 1])) }
        }
    }

    @Test("A Stem that ends in zeros may be one whose end was never saved: both say Repair failed, however few the zeros",
          arguments: [DestinationKind.device, .drive], [12_000, 500])
    func endNeverSaved(torn: DestinationKind, zeros: Int) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate / 2, rate])
        try write(silence(zeros), at: rate - zeros, of: try #require(folders[torn]), stem: torn == .device ? 0 : 1)
        let recorder = await repair(late: false)
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(check(show) != .passed)
    }

    @Test("A silent channel looks the same as an end that was never saved, so both still say Repair failed")
    func silentChannel() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate, rate / 2], drive: [rate / 2, rate / 2, rate])
        try write(silence(rate), at: 0, of: try #require(folders[.device]), stem: 0)
        try write(silence(rate / 2), at: 0, of: try #require(folders[.drive]), stem: 0)
        let recorder = await repair(late: false)
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(check(show) != .passed)
    }

    @Test("Silence a Repair cut short had written for lost audio is never taken for the audio", arguments: [false, true])
    func cutShortAfterWritingSilence(inBoth: Bool) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2, rate / 3], drive: [rate / 2, rate, rate / 2])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        let recorder = try await repairCutShort {
            try write(cut.samples(rate / 3..<rate / 2, stem: 2) + silence(rate / 2), at: rate / 3, of: device, stem: 2)
            if inBoth { try write(silence(rate / 2), at: rate / 2, of: drive, stem: 2) }
        }
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(check(show) != .passed)
    }

    @Test("Silence the Device already had a Gap for is lost where the Drive's Stem had ended, also after a Repair cut short",
          arguments: [30_000..<36_000, 24_000..<48_000, 24_000..<36_000, 36_000..<48_000], [false, true])
    func knownSilence(silent: Range<Int>, again: Bool) async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(
            rate: rate, device: [rate, rate / 2], drive: [rate / 2, rate], gaps: [.init(copy: .device, start: silent.lowerBound, end: silent.upperBound)])
        let device = try #require(folders[.device])
        let recorder = again
            ? try await repairCutShort { try write(cut.samples(rate / 2..<rate, stem: 1), at: rate / 2, of: device, stem: 1) }
            : await repair(late: false)
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(check(show) != .passed)
    }

    @Test("A Gap that a Repair cut short had filled halfway keeps the Copy from saying Repaired")
    func halfFilledSilence() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(
            rate: rate, device: [rate, rate / 2], drive: [rate / 2, rate], gaps: [.init(copy: .device, start: rate / 4, end: rate / 2)])
        let device = try #require(folders[.device])
        let recorder = try await repairCutShort { try write(cut.samples(rate / 4..<rate * 3 / 8, stem: 0), at: rate / 4, of: device, stem: 0) }
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(check(show) != .passed)
    }

    @Test("A Stem that can't be read in one Copy is still Repair failed there, whatever the other Copy lacks",
          arguments: [DestinationKind.device, .drive], [false, true])
    func unreadableStem(bad: DestinationKind, late isLate: Bool) async throws {
        let rate = 48_000
        let torn = [rate, nil, rate], short = [rate / 2, rate, rate]
        let (show, folders) = try cut.cutOffTake(rate: rate, device: bad == .device ? torn : short, drive: bad == .drive ? torn : short)
        let recorder = await repair(late: isLate)
        #expect(recorder.copies[bad] == .repairFailed)
        #expect(try cut.isWhole(try #require(folders[bad == .device ? .drive : .device]), frames: rate, channels: [1, 1, 1]))
        #expect(check(show) != .passed)
    }

    @Test("A Stem that can't be written is still Repair failed there, though its audio is the same in both", arguments: [DestinationKind.device, .drive])
    func unwritableStem(bad: DestinationKind) async throws {
        let rate = 48_000
        let (_, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2, rate], drive: [rate / 2, rate, rate])
        let stem = try #require(folders[bad]).appending(path: cut.stemFile(2))
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: stem.path)
        let recorder = await repair(late: false)
        #expect(recorder.copies[bad] == .repairFailed)
    }

    @Test("Copies that differ in a Gap aren't Repaired: a Drive that lost power holds zeros before its Stem's end, and the Device's audio stays")
    func copiesDiffer() async throws {
        let rate = 48_000
        let (show, folders) = try cut.cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate * 3 / 4, rate])
        try write(silence(rate / 8), at: rate * 5 / 8, of: try #require(folders[.drive]), stem: 0)
        let recorder = await repair(late: false)
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
        #expect(try cut.isWhole(try #require(folders[.device]), frames: rate, channels: [1, 1]))
        #expect(check(show) != .passed)
    }
}
