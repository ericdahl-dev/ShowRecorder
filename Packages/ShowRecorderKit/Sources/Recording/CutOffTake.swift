import BroadcastWave
import Destinations
import Foundation
import TakeFile

/// Finishes a Take cut off by a crash or a kill, at the next launch (#319). A Take that finished set the Show's
/// `lastTakeEndedAt`; a last Take that started after it (or with none) was cut off.
///
/// - Each Stem's header is rewritten to cover the whole samples on disk: a header is committed every 2 s, so up to
///   2 s of audio that reached the disk would otherwise be hidden. A torn last sample is cut off and the pad byte
///   added. A Stem whose header isn't the size this writer makes is left alone rather than risk its audio.
/// - A Copy is as long as its shortest Stem (0 for one that can't be read). What it lacks up to the Take's end is a Gap in
///   `Take.json`, which Repair then fills from the other Copy (#1495).
/// - A Take whose Drive wasn't there stays marked (`abandonedCopies` names both Copies), and so does one whose Gaps Repair
///   has still to fill: `finishMarked` looks at both Copies again once the Drive is back (#1503).
/// - Levels aren't worked out (that would read every sample at launch); Markers are already in the Stems up to the
///   last header commit.
enum CutOffTake {
    struct Found {
        var metadata: TakeMetadata
        var folders: [DestinationKind: URL]
        /// When the Take ended, from its longest Copy.
        var endedAt: Date
    }

    /// The most the writer gives one Stem before the next while it records: how far apart a kill between two writes leaves a
    /// Copy's Stems. (The Pre-roll goes to each Stem in one piece, so a kill during it leaves more, which is a true Gap.)
    private static let writeFrames = 4096

    /// What `abandonedCopies` says of a cut-off Take that isn't finished in both Copies yet. Stop's own marker names only the
    /// Copy it gave up on; one that names both is taken up here too, since neither Copy was finished then either.
    private static let mark = DestinationKind.allCases

    /// The last Take of the Show at `deviceShow` (and its Drive Copy at `driveShow`, when reachable), finished if it
    /// was cut off; nil when the Show's last Take finished normally or there is none.
    static func finish(deviceShow: URL, driveShow: URL?, lastTakeEndedAt: Date?) -> Found? {
        let fm = FileManager.default
        let numbers = ((try? fm.contentsOfDirectory(atPath: deviceShow.path)) ?? [])
            .compactMap { $0.hasPrefix("Take ") ? Int($0.dropFirst(5)) : nil }
        guard let last = numbers.max() else { return nil }
        let name = TakeMetadata.name(take: last)
        let deviceTake = deviceShow.appending(path: name, directoryHint: .isDirectory)
        var driveTake = driveShow.map { $0.appending(path: name, directoryHint: .isDirectory) }
            .flatMap { fm.fileExists(atPath: $0.path) ? $0 : nil }
        // Drive only (ADR 0006): a Take that never lost its Drive has no Take.json on the Device, only its standby's
        // empty folder; the Drive's Take.json says what the Take is.
        let deviceMetadata = try? TakeMetadata.read(fromTakeFolder: deviceTake)
        let driveMetadata = driveTake.flatMap { try? TakeMetadata.read(fromTakeFolder: $0) }
        guard let metadata = deviceMetadata ?? driveMetadata else { return nil }
        if let lastTakeEndedAt, metadata.startedAt <= lastTakeEndedAt { return nil }
        // Another Drive with a Show of this name: not this Take's Drive.
        if let driveMetadata, !isSameTake(metadata, driveMetadata) { driveTake = nil }
        return look(at: metadata, deviceTake: deviceTake, driveTake: driveTake, deviceHasTakeJson: deviceMetadata != nil)
    }

    /// The Shows in `deviceFolder` with a marked Take, by name. Reads only the Device.
    static func markedShows(in deviceFolder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(at: deviceFolder, includingPropertiesForKeys: nil)) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") && ShowDeleter.isRealFolder($0) }
            .filter { ShowList.takeMetadata(in: $0).contains { isMarked($0.take) } }
            .map(\.lastPathComponent).sorted()
    }

    /// Looks at the marked Takes of the Show at `deviceShow` again, now that `driveShow` may hold their Drive Copies, in Take
    /// order. A Take not on this Drive stays marked, and so does one with Gaps, until Repair has written its result to the Drive.
    static func finishMarked(deviceShow: URL, driveShow: URL, skipping: Set<Int> = []) -> [Found] {
        ShowList.takeMetadata(in: deviceShow).filter { isMarked($0.take) && !skipping.contains($0.take.take) }
            .sorted { $0.take.take < $1.take.take }
            .compactMap { deviceTake, metadata in
                let driveTake = driveShow.appending(path: deviceTake.lastPathComponent, directoryHint: .isDirectory)
                guard let onDrive = try? TakeMetadata.read(fromTakeFolder: driveTake), isSameTake(metadata, onDrive) else { return nil }
                return look(at: metadata, deviceTake: deviceTake, driveTake: driveTake, deviceHasTakeJson: true, again: true)
            }
    }

    static func isMarked(_ metadata: TakeMetadata) -> Bool { metadata.abandonedCopies.map(Set.init) == Set(mark) }

    /// Whether two Copies' `Take.json` are of one Take: begun at the same time, with the same Stems.
    private static func isSameTake(_ a: TakeMetadata, _ b: TakeMetadata) -> Bool {
        a.startedAt == b.startedAt && a.timeReference == b.timeReference && a.usbChannels.map(\.stemFile) == b.usbChannels.map(\.stemFile)
    }

    /// Finishes the Stems of both Copies, records what each lacks and writes their `Take.json`.
    /// - Parameter again: a marked Take's later look: nil, with the Device's `Take.json` as it was, when the Drive's can't be
    ///   written (the Drive went away meanwhile, so what was read of it can't be trusted).
    private static func look(at metadata: TakeMetadata, deviceTake: URL, driveTake: URL?, deviceHasTakeJson: Bool, again: Bool = false) -> Found? {
        let fm = FileManager.default
        var metadata = metadata

        // Drive only: a Take.json that doesn't list the stand-ins (the Drive failed before taking that write, and the
        // Device's own was never written) leaves only the `Stand-in <start>` folders to say there were any (#632).
        // Only a name this app makes counts: "Stand-in -1", "Stand-in 0300" and the like are someone else's folders.
        let standInStarts = ((try? fm.contentsOfDirectory(atPath: deviceTake.path)) ?? [])
            .compactMap { name -> Int? in
                guard name.hasPrefix("Stand-in "), let start = Int(name.dropFirst("Stand-in ".count)), start >= 0,
                      TakeMetadata.StandIn(start: start, end: start).folderName == name else { return nil }
                return start
            }.sorted()
        if metadata.standIns?.isEmpty != false, !standInStarts.isEmpty {
            metadata.standIns = standInStarts.map { .init(start: $0, end: $0) }
        }

        var copies: [(kind: DestinationKind, folder: URL)] = []
        // The Device is a Copy when it has the Take's Take.json or Stems (its Take.json may have failed to write), or
        // holds stand-ins.
        if deviceHasTakeJson || !standInStarts.isEmpty
            || metadata.usbChannels.contains(where: { fm.fileExists(atPath: deviceTake.appending(path: $0.stemFile).path) }) {
            copies.append((.device, deviceTake))
        } else if (try? fm.contentsOfDirectory(atPath: deviceTake.path).isEmpty) == true {
            // The standby's empty folder goes, as at Stop.
            try? fm.removeItem(at: deviceTake)
        }
        if let driveTake { copies.append((.drive, driveTake)) }
        let info = StemWriter.Info(
            sampleRate: metadata.sampleRate, description: "", originator: "ShowRecorder",
            timeReference: metadata.timeReference, originationDate: metadata.startedAt)
        var lengths: [DestinationKind: Int] = [:]
        var stemFrames: [DestinationKind: [Int]] = [:]
        var longest = 0
        for copy in copies {
            // Drive only: the Device holds stand-ins, each in its own folder from its own Take frame, not a Copy.
            if copy.kind == .device, let standIns = metadata.standIns {
                metadata.standIns = standIns.map { standIn in
                    var standInInfo = info
                    standInInfo.timeReference += UInt64(standIn.start)
                    let frames = metadata.usbChannels
                        .compactMap { finishStem(at: copy.folder.appending(path: standIn.folderName).appending(path: $0.stemFile), info: standInInfo) }
                        .max() ?? 0
                    return .init(start: standIn.start, end: standIn.start + Int(frames))
                }
                let end = metadata.standIns?.map(\.end).max() ?? 0
                lengths[.device] = end
                longest = max(longest, end)
                continue
            }
            let stems = metadata.usbChannels.map { Int(finishStem(at: copy.folder.appending(path: $0.stemFile), info: info) ?? 0) }
            stemFrames[copy.kind] = stems
            lengths[copy.kind] = stems.min() ?? 0
            longest = max(longest, stems.max() ?? 0)
            // The end the Device lacked when it was looked at alone gives way to the one worked out below from both Copies.
            if again, copy.kind == .device { metadata.gaps.removeAll { missingEnds(lengths, longest: longest).contains($0) } }
        }
        // A Drive only Take has no Device Copy to have Gaps in.
        for gap in missingEnds(lengths, longest: longest) where !metadata.gaps.contains(gap) && (metadata.standIns == nil || gap.copy != .device) {
            metadata.gaps.append(gap)
        }
        if let driveTake, let onDevice = stemFrames[.device], let onDrive = stemFrames[.drive] {
            // Said before Repair starts: one cut short may leave silence in a Stem, which then looks as if it had the audio.
            let lost = lostGaps(metadata, in: [(.device, deviceTake, onDevice), (.drive, driveTake, onDrive)])
            for gap in lost where !metadata.repairs.contains(where: { $0.copy == gap.copy && $0.start == gap.start && $0.end == gap.end }) {
                metadata.repairs.append(.init(copy: gap.copy, start: gap.start, end: gap.end, outcome: .failed))
            }
        }
        // Looked at again when the Drive is back (one the Show was never written to has nothing to look at), and until Repair is done.
        let waitsForDrive = driveTake == nil && ShowFile.read(from: deviceTake.deletingLastPathComponent())?.driveCopyWritten == true
        metadata.abandonedCopies = waitsForDrive || (driveTake != nil && !metadata.gaps.isEmpty) ? mark : nil
        for copy in copies.reversed() {
            guard (try? metadata.write(to: copy.folder)) == nil, copy.kind == .drive, again else { continue }
            return nil
        }
        // With Gaps, once Repair has filled them.
        if metadata.gaps.isEmpty { evenLastWrite(of: metadata, in: copies.map(\.folder)) }
        let seconds = metadata.sampleRate > 0 ? Double(longest) / Double(metadata.sampleRate) : 0
        return Found(metadata: metadata, folders: Dictionary(uniqueKeysWithValues: copies.map { ($0.kind, $0.folder) }), endedAt: metadata.startedAt.addingTimeInterval(seconds))
    }

    /// What each Copy lacks at its end, from its shortest Stem's length and the longest Stem of all.
    private static func missingEnds(_ lengths: [DestinationKind: Int], longest: Int) -> [TakeMetadata.Gap] {
        let coverage = CopyCoverage(stemLengths: lengths)
        // Where no Copy has every Stem to the longest one's end: within a write of it, that is where the app died, the Take's
        // end and not a loss. Further apart, audio is gone, and every Copy has a Gap up to there.
        return coverage.gaps(takeEnd: longest - coverage.end <= writeFrames ? coverage.end : longest)
    }

    /// Makes both Copies end the same where a kill between two writes left a Stem up to a write longer in one: the shorter one
    /// gets the end it lacks from the other, and nothing already there is written over (#1505). Only for a Take that isn't
    /// looked at again: the look and Repair's guard for the Device's audio go by the lengths the Take was cut off at.
    /// - Parameter folders: the Device's Copy, then the Drive's; with only one there is nothing to do.
    static func evenLastWrite(of metadata: TakeMetadata, in folders: [URL]) {
        guard folders.count == 2, metadata.standIns == nil else { return }
        for stem in metadata.usbChannels.map(\.stemFile) {
            let files = folders.map { $0.appending(path: stem) }
            let frames = files.compactMap { try? Int(StemFile.inspect($0).framesOnDisk) }
            guard frames.count == 2, frames[0] != frames[1], abs(frames[0] - frames[1]) <= writeFrames else { continue }
            let short = frames[0] < frames[1] ? 0 : 1
            // One that can't be written stays short, and the check before deleting the Device's Copy refuses, as it should.
            try? StemRepair.fill(
                target: files[short], from: files[1 - short], ranges: [], length: frames[1 - short],
                markers: metadata.stemCues(for: DestinationKind.allCases[short]))
        }
    }

    /// The Gaps with audio neither Copy has: where both have one, and some Stem has the audio in neither (#1504). Each Copy may
    /// still have the Stems the other lacks, which is no loss. A Copy silent in every Stem there has none of them: a Gap
    /// is held as silence. `frames` are its Stems' lengths.
    private static func lostGaps(_ metadata: TakeMetadata, in copies: [(kind: DestinationKind, folder: URL, frames: [Int])]) -> [TakeMetadata.Gap] {
        let stems = metadata.usbChannels.map(\.stemFile)
        func holdsAudio(_ folder: URL, _ range: Range<Int>) -> Bool {
            // A second or so of every Stem at a time, so a silent channel isn't read to its end while another has audio.
            stride(from: range.lowerBound, to: range.upperBound, by: 48_000).contains { start in
                let part = start..<min(start + 48_000, range.upperBound)
                return stems.contains { TakeRepair.holdsAudio(folder.appending(path: $0), in: part) }
            }
        }
        // A Stem that ends in silence may be one whose end was never saved, so nothing here can be trusted to be whole. 64
        // frames: live audio has noise in them, and an unsaved end can be short.
        lazy var endsInSilence = copies.contains { copy in
            zip(stems, copy.frames).contains { stem, end in
                end > 0 && !TakeRepair.holdsAudio(copy.folder.appending(path: stem), in: max(0, end - 64)..<end)
            }
        }
        var lost: [Range<Int>] = []
        for gap in metadata.gaps where gap.copy == .device {
            for other in metadata.gaps where other.copy == .drive {
                let range = (gap.start..<gap.end).clamped(to: other.start..<other.end)
                guard !range.isEmpty else { continue }
                if endsInSilence {
                    lost.append(range)
                    continue
                }
                let holding = copies.filter { copy in copy.frames.contains { $0 >= range.upperBound } && holdsAudio(copy.folder, range) }
                if stems.indices.contains(where: { stem in !holding.contains { $0.frames[stem] >= range.upperBound } }) { lost.append(range) }
            }
        }
        return metadata.gaps.filter { gap in lost.contains { $0.overlaps(gap.start..<gap.end) } }
    }

    /// Rewrites the Stem's header to cover its whole samples on disk, unless it already does. Returns its frames,
    /// or nil when it isn't there or isn't a Stem this writer made.
    static func finishStem(at url: URL, info: StemWriter.Info) -> UInt64? {
        guard let stem = try? StemFile.inspect(url) else { return nil }
        // Resuming truncates at this writer's header size plus the frames: a different header would lose audio.
        guard stem.dataStart == UInt64(StemWriter.dataStart) else { return stem.frameCount }
        let onDisk = stem.framesOnDisk
        let dataBytes = onDisk * UInt64(stem.bytesPerFrame)
        let finished = stem.declaredBytes == dataBytes && stem.bytesOnDisk == dataBytes + dataBytes % 2
        guard !finished else { return onDisk }
        guard let writer = try? StemWriter.open(url: url, info: info, resumingAt: onDisk), (try? writer.finalize()) != nil else {
            return stem.frameCount
        }
        return onDisk
    }
}
