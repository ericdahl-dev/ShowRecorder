import BroadcastWave
import Destinations
import Foundation
@testable import Recording
@testable import TakeFile
import Testing

private let rates = [44_100, 48_000, 88_200, 96_000]

/// A Take cut off by a crash or a power cut can leave a Copy's Stems at different lengths. A Copy is only as long as its
/// shortest Stem, so what any Stem lacks is a Gap, and the Copy never reads as whole (#1495).
@MainActor
@Suite("Cut-off Take: Stems of different lengths")
struct CutOffTakeGapsTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "CutOffTakeGapsTests-\(UUID().uuidString)")
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }

    /// Stem `stem`'s audio over `frames`, interleaved when it has two channels: every sample tells its frame and channel.
    func samples(_ frames: Range<Int>, stem: Int, channels: Int = 1) -> [Float] {
        let sample = counting()
        var out: [Float] = []
        out.reserveCapacity(frames.count * channels)
        for frame in frames { for channel in 0..<channels { out.append(sample(frame, stem * 2 + channel)) } }
        return out
    }

    func stemFile(_ stem: Int) -> String { "0\(stem + 1) USB 0\(stem + 1).wav" }

    /// A Take the app died in: each Copy's Stems hold the frames given (nil: a file that can't be read),
    /// closed at a header commit and never finalized. A Copy given as nil isn't there. A Copy's own `gaps` are silence in its Stems.
    func cutOffTake(
        rate: Int, device deviceStems: [Int?], drive driveStems: [Int?]?, channels: [Int]? = nil, gaps: [TakeMetadata.Gap] = []
    ) throws -> (show: Show, folders: [DestinationKind: URL]) {
        var show = try Show.create(in: device, drive: driveStems == nil ? nil : drive, on: RecordingTakeTests.showDay)
        let folders = try show.createNextTakeFolder()
        let channels = channels ?? deviceStems.map { _ in 1 }
        var metadata = TakeMetadata(
            show: show.name, take: 1, startedAt: RecordingTakeTests.showDay, sampleRate: rate, timeReference: 0,
            usbChannels: channels.indices.map { stem in
                var channel = TakeMetadata.USBChannel(usbChannel: stem + 1, stemFile: stemFile(stem), source: .fallback(usbChannel: stem + 1))
                channel.channels = channels[stem] == 1 ? nil : channels[stem]
                return channel
            })
        metadata.gaps = gaps
        for (kind, stems) in [(DestinationKind.device, deviceStems)] + (driveStems.map { [(.drive, $0)] } ?? []) {
            let folder = try #require(folders[kind])
            try metadata.write(to: folder)
            for (stem, frames) in stems.enumerated() {
                let url = folder.appending(path: stemFile(stem))
                guard let frames else {
                    try Data(repeating: 0xAB, count: 37).write(to: url)
                    continue
                }
                let info = StemWriter.Info(
                    sampleRate: rate, description: "", originator: "ShowRecorder", timeReference: 0,
                    originationDate: RecordingTakeTests.showDay, channels: channels[stem])
                let writer = try StemWriter.open(url: url, info: info, resumingAt: nil)
                var audio = samples(0..<frames, stem: stem, channels: channels[stem])
                for gap in gaps where gap.copy == kind {
                    for index in (gap.start * channels[stem]..<gap.end * channels[stem]).clamped(to: audio.indices) { audio[index] = 0 }
                }
                try audio.withUnsafeBufferPointer { try writer.append($0) }
                try writer.commitHeader()
            }
        }
        return (show, folders)
    }

    func finish(_ show: Show) throws -> TakeMetadata {
        try #require(CutOffTake.finish(deviceShow: show.folder, driveShow: show.driveFolder, lastTakeEndedAt: nil)).metadata
    }

    /// The next launch: the Take is finished and Repair has run.
    func relaunch(drive connected: Bool = true) async -> Recorder {
        let drive = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { connected ? DriveAccess(folder: drive) : nil }, now: { RecordingTakeTests.showDay },
            destinationCheckInterval: nil)
        await recorder.waitForRepair()
        return recorder
    }

    /// Whether every Stem in `folder` is the whole Take, sample for sample.
    func isWhole(_ folder: URL, frames: Int, channels: [Int]) throws -> Bool {
        try channels.indices.allSatisfy { stem in
            let url = folder.appending(path: stemFile(stem))
            return try StemFile.inspect(url).frameCount == UInt64(frames)
                && StemWriter.readSamples(url: url, frames: 0..<frames) == samples(0..<frames, stem: stem, channels: channels[stem])
        }
    }

    // MARK: - What is recorded

    @Test("One Stem shorter than the Copy's others is a Gap in that Copy, from where the short Stem ends", arguments: rates, [DestinationKind.device, .drive])
    func shortStemIsAGap(rate: Int, short: DestinationKind) throws {
        let end = rate / 2
        let whole = [end, end, end], cut = [end, end / 2, end]
        let (show, folders) = try cutOffTake(rate: rate, device: short == .device ? cut : whole, drive: short == .drive ? cut : whole)

        #expect(try finish(show).gaps == [.init(copy: short, start: end / 2, end: end)])
        for folder in folders.values { #expect(try TakeMetadata.read(fromTakeFolder: folder).gaps.count == 1) }
    }

    @Test("Stems of equal length in both Copies are whole: no Gap", arguments: rates)
    func equalLengthsAreWhole(rate: Int) async throws {
        let (show, folders) = try cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate])
        _ = await relaunch()
        #expect(ShowFile.read(from: show.folder)?.lastTakeEndedAt == RecordingTakeTests.showDay.addingTimeInterval(1))
        for (kind, folder) in folders {
            let take = try TakeMetadata.read(fromTakeFolder: folder)
            #expect(take.gaps.isEmpty)
            #expect(take.outcome(ofCopy: kind) == .complete)
        }
    }

    @Test("With one Copy, a short Stem is still a Gap in it: nothing else has the audio", arguments: rates)
    func onlyTheDevice(rate: Int) async throws {
        let (_, folders) = try cutOffTake(rate: rate, device: [rate / 2, rate / 4], drive: nil)
        _ = await relaunch(drive: false)
        let take = try TakeMetadata.read(fromTakeFolder: try #require(folders[.device]))
        #expect(take.gaps == [.init(copy: .device, start: rate / 4, end: rate / 2)])
        #expect(take.outcome(ofCopy: .device) == .hasGaps)
    }

    @Test("Stems one write apart, where no Copy has the rest, are the Take's end and not a loss; a frame more is a Gap")
    func killedBetweenTwoWrites() throws {
        let block = 4_096
        let (alone, _) = try cutOffTake(rate: 48_000, device: [48_000, 48_000 - block], drive: nil)
        #expect(try finish(alone).gaps.isEmpty)
        let (both, _) = try cutOffTake(rate: 48_000, device: [48_000, 48_000 - block], drive: [48_000 - 100, 48_000 - block - 300])
        #expect(try finish(both).gaps == [.init(copy: .drive, start: 48_000 - block - 300, end: 48_000 - block)], "only what the Device can fill")
        let (more, _) = try cutOffTake(rate: 48_000, device: [48_000, 48_000 - block - 1], drive: nil)
        #expect(try finish(more).gaps == [.init(copy: .device, start: 48_000 - block - 1, end: 48_000)])
    }

    @Test("A Gap Take.json already has is kept, and finishing again adds none twice")
    func existingGaps() throws {
        let known = [TakeMetadata.Gap(copy: .drive, start: 100, end: 200), .init(copy: .drive, start: 24_000, end: 48_000)]
        let (show, _) = try cutOffTake(rate: 48_000, device: [48_000, 48_000], drive: [48_000, 24_000], gaps: Array(known.prefix(1)))
        #expect(try finish(show).gaps == known)
        #expect(try finish(show).gaps == known)
    }

    // MARK: - What Repair does with it

    @Test("At the next launch Repair fills the Copy with the short Stem from the other, and both are whole and pass the Drive check", arguments: ShortStem.all)
    func repairsTheShortStem(_ short: ShortStem) async throws {
        // A stereo pair's one file next to two mono Stems.
        let rate = short.rate, end = rate / 2, channels = [2, 1, 1]
        let whole = [end, end, end]
        var cut = whole
        cut[short.stem] = short.frames
        let (show, folders) = try cutOffTake(
            rate: rate, device: short.copy == .device ? cut : whole, drive: short.copy == .drive ? cut : whole, channels: channels)
        let recorder = await relaunch()

        #expect(recorder.copies[short.copy] == .repaired)
        #expect(recorder.copies[short.copy == .device ? .drive : .device] == .complete)
        for folder in folders.values { #expect(try isWhole(folder, frames: end, channels: channels)) }
        #expect(CopyCheck.verify(show: show.name, device: device, drive: drive) == .passed)
    }

    /// One short Stem of the three (the first is a stereo pair) in one Copy.
    struct ShortStem: Sendable {
        var rate: Int
        var copy: DestinationKind
        var stem: Int
        /// 0 is a file with a header and no audio.
        var frames: Int

        static let all: [ShortStem] = rates.flatMap { rate in
            [DestinationKind.device, .drive].flatMap { copy in
                [(0, rate / 3), (1, rate / 4), (2, 0)].map { ShortStem(rate: rate, copy: copy, stem: $0.0, frames: $0.1) }
            }
        }
    }

    @Test("A whole Copy shorter than the other is filled from it, in both directions", arguments: rates, [DestinationKind.device, .drive])
    func repairsTheShortCopy(rate: Int, short: DestinationKind) async throws {
        let end = rate / 2
        let whole = [end, end], cut = [end / 2, end / 2]
        let (_, folders) = try cutOffTake(rate: rate, device: short == .device ? cut : whole, drive: short == .drive ? cut : whole)
        let recorder = await relaunch()
        #expect(recorder.copies[short] == .repaired)
        for folder in folders.values { #expect(try isWhole(folder, frames: end, channels: [1, 1])) }
    }

    @Test("Filling the Device's short Stem never writes over what its other Stems hold: the Drive may hold zeros there")
    func deviceAudioIsNotOverwritten() async throws {
        let rate = 48_000
        let (_, folders) = try cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate, rate])
        // A Drive that lost power: the first Stem is as long as the Take, but its end was never written.
        let torn = try StemWriter.reopen(url: try #require(folders[.drive]).appending(path: stemFile(0)))
        try [Float](repeating: 0, count: rate / 4).withUnsafeBufferPointer { try torn.overwrite($0, atFrame: UInt64(rate * 3 / 4)) }
        try torn.finalize()
        _ = await relaunch()
        #expect(try isWhole(try #require(folders[.device]), frames: rate, channels: [1, 1]))
    }

    @Test("Silence the Device already had a Gap for is filled in its longer Stems too, wherever it lies past or across the short Stem's end",
          arguments: [36_000..<48_000, 24_000..<48_000, 24_000..<36_000, 20_000..<30_000, 20_000..<48_000])
    func knownSilenceIsFilled(silent: Range<Int>) async throws {
        let rate = 48_000
        let (_, folders) = try cutOffTake(
            rate: rate, device: [rate, rate / 2], drive: [rate, rate], gaps: [.init(copy: .device, start: silent.lowerBound, end: silent.upperBound)])
        let recorder = await relaunch()
        #expect(recorder.copies[.device] == .repaired)
        #expect(try isWhole(try #require(folders[.device]), frames: rate, channels: [1, 1]))
    }

    @Test("A silent end is still filled in the Device's other Stems when one can't be read (#880)")
    func silentEndNextToAnUnreadableStem() throws {
        let rate = 48_000
        let (_, folders) = try cutOffTake(
            rate: rate, device: [rate, nil], drive: [rate, rate], gaps: [.init(copy: .device, start: 36_000, end: rate)])
        let device = try #require(folders[.device]), drive = try #require(folders[.drive])
        let repairs = TakeRepair.fill(
            copies: [.init(kind: .device, folder: device), .init(kind: .drive, folder: drive)], metadata: try TakeMetadata.read(fromTakeFolder: device))
        #expect(try isWhole(device, frames: rate, channels: [1]))
        #expect(repairs == [.init(copy: .device, start: 36_000, end: rate, outcome: .failed)])
    }

    @Test("A Stem that can't be read leaves its Copy with a Gap Repair can't fill, and nothing of either Copy is removed", arguments: [DestinationKind.device, .drive])
    func unreadableStem(bad: DestinationKind) async throws {
        let rate = 48_000
        let (show, folders) = try cutOffTake(
            rate: rate, device: bad == .device ? [rate, nil] : [rate, rate], drive: bad == .drive ? [rate, nil] : [rate, rate])
        let recorder = await relaunch()

        let other: DestinationKind = bad == .device ? .drive : .device
        #expect(recorder.copies[bad] == .repairFailed)
        #expect(recorder.copies[other] == .complete)
        #expect(try TakeMetadata.read(fromTakeFolder: try #require(folders[other])).gaps == [.init(copy: bad, start: 0, end: rate)])
        #expect(try isWhole(try #require(folders[other]), frames: rate, channels: [1, 1]), "the only full Copy is as it was")
        #expect(try isWhole(try #require(folders[bad]), frames: rate, channels: [1]), "so is the Stem that could be read")
        #expect(CopyCheck.verify(show: show.name, device: device, drive: drive) != .passed)
    }

    @Test("The same Stem short in both Copies is lost audio: both say so")
    func shortInBothCopies() async throws {
        let rate = 48_000
        _ = try cutOffTake(rate: rate, device: [rate, rate / 2], drive: [rate, rate / 2])
        let recorder = await relaunch()
        #expect(recorder.copies[.device] == .repairFailed)
        #expect(recorder.copies[.drive] == .repairFailed)
    }

    @Test("Stems a few frames apart in one Copy, with the audio in the other, read as Repaired and are no problem to the operator")
    func tinyDifferenceIsNoAlarm() async throws {
        let rate = 48_000
        let (_, folders) = try cutOffTake(rate: rate, device: [rate, rate], drive: [rate, rate - 240])
        let recorder = await relaunch()
        let summary = try #require(CopySummary.ofLastTake(recorder.copies, dropoutCount: 0))
        #expect(!summary.isProblem)
        #expect(summary.text == "Device copy: complete · Drive copy: Repaired")
        #expect(try isWhole(try #require(folders[.drive]), frames: rate, channels: [1, 1]))
    }
}
