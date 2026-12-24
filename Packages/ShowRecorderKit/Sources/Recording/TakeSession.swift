import BroadcastWave
import Destinations
import Foundation
import MixerLink

/// One Stem's file name and Source name, kept so a Copy that joins mid-Take can create the same Stems.
struct StemSpec {
    var file: String
    var description: String
    /// False for a USB Channel this Take doesn't record (Free records 2): it is captured like the others, so
    /// every channel stays in step, but its samples go nowhere and no file is made.
    var isRecorded = true
    /// Set on both USB Channels of a stereo pair recorded as one file (#1088): which side of `file` this channel is. The
    /// left one comes first, and the right one right after it.
    var stereoSide: StereoSide?

    enum StereoSide {
        case left, right
    }

    /// The Info for this Stem's file: its Source name, and 2 channels for a stereo pair.
    func info(from base: StemWriter.Info) -> StemWriter.Info {
        var info = base.described(description)
        info.channels = stereoSide == nil ? 1 : 2
        return info
    }

    /// Appends one sink per spec, in order, to `sinks`: `unrecorded` for a channel the Take doesn't record, the Stem `open`
    /// makes for a mono one, and for a stereo pair the two lanes of the one Stem `open` makes for its left channel. Appended
    /// one by one, so a caller that catches an error can finalize what was made.
    static func appendSinks(
        for specs: [StemSpec], to sinks: inout [any StemSink], open: (_ index: Int, StemSpec) throws -> any StemSink,
        unrecorded: (_ index: Int) -> any StemSink
    ) throws {
        var right: (any StemSink)?
        for (index, spec) in specs.enumerated() {
            guard spec.isRecorded else {
                sinks.append(unrecorded(index))
                continue
            }
            switch spec.stereoSide {
            case nil:
                sinks.append(try open(index, spec))
            case .left:
                let lanes = StereoPair.lanes(writingTo: try open(index, spec))
                sinks.append(lanes.left)
                right = lanes.right
            case .right:
                guard let lane = right else { preconditionFailure("a stereo pair's right channel comes right after its left") }
                sinks.append(lane)
                right = nil
            }
        }
    }

    /// `counts` (one per spec) with both channels of a stereo pair at the lower of the two: its file holds whole frames only.
    static func evenPairs(_ counts: [UInt64], specs: [StemSpec]) -> [UInt64] {
        var counts = counts
        for index in specs.indices.dropLast() where specs[index].stereoSide == .left && specs[index].isRecorded {
            let frames = min(counts[index], counts[index + 1])
            counts[index] = frames
            counts[index + 1] = frames
        }
        return counts
    }
}

/// Opens a stereo pair's Stem once for the two stand-in sinks of a Drive only Take's standby (#196, #1088), whichever asks
/// first, and gives each its lane.
final class StereoPairOpener: @unchecked Sendable {
    private let lock = NSLock()
    private let open: () throws -> any StemSink
    /// The one open, kept if it failed too: a second try for the other side would record this one as silence (#602).
    private var opened: Result<(left: any StemSink, right: any StemSink), any Error>?

    init(open: @escaping () throws -> any StemSink) {
        self.open = open
    }

    func lane(_ side: StemSpec.StereoSide) throws -> any StemSink {
        try lock.withLock {
            let opened = self.opened ?? Result { StereoPair.lanes(writingTo: try open()) }
            self.opened = opened
            let lanes = try opened.get()
            return side == .left ? lanes.left : lanes.right
        }
    }
}

/// Where an unrecorded USB Channel's samples go: counted, never written.
final class DiscardingSink: StemSink {
    private(set) var frameCount: UInt64

    init(frameCount: UInt64 = 0) {
        self.frameCount = frameCount
    }

    func append(_ samples: UnsafeBufferPointer<Float>) throws { frameCount += UInt64(samples.count) }
    func commitHeader() throws {}
    func finalize() throws {}
    func setMarkers(_ markers: [StemMarker]) throws -> Int { markers.count }
}

/// The running Take's Copies. Owns one record per Copy (its folder, feed, writer and, for the Drive,
/// the access held for the Take) and everything that changes while the Take runs: Markers, Gaps,
/// a Drive joining or rejoining, a Copy retiring for lack of space. `Recorder` keeps Ready state and
/// decides when a Take starts and stops.
@MainActor
final class TakeSession {
    /// One Copy of the Take.
    struct CopyRecord {
        let kind: DestinationKind
        var folder: URL
        let feed: CopyFeed
        var writer: TakeWriter
        /// Gaps from this Copy's earlier writers, before a Drive rejoined.
        var earlierGaps: [Range<Int>] = []
        /// Audio this Copy's earlier writers dropped, kept where the Stems resumed after it (#604).
        var earlierDropped: [Range<Int>] = []
        /// Held until the Take is finished and Repaired. Only the Drive has one.
        var access: DriveAccess?

        /// The Dropout cue points the resumed Stems still need: the writer only knows its own Dropouts (#604).
        var earlierDropCues: [StemMarker] { Self.dropCues(earlierDropped) }

        static func dropCues(_ dropped: [Range<Int>]) -> [StemMarker] {
            dropped.map { StemMarker(position: UInt32(clamping: $0.lowerBound), label: "Dropout") }
        }

        /// Stretches written as silence in this Copy because it joined after the Take began, as Take frames.
        var gaps: [Range<Int>] { earlierGaps + (writer.leadGap.map { [$0] } ?? []) }

        /// Whether its ring had no room for some audio. It shows at once; the writer only logs the Dropout once it wakes, which
        /// a stuck write delays.
        var overflowed: Bool { feed.ring.overflowedFrames.load(ordering: .relaxed) > 0 }
    }

    /// What `checkDestinations` found.
    enum Check: Equatable {
        case carryOn
        /// The last healthy Copy is about to fill: the caller should end the Take.
        case outOfSpace
    }

    /// What Repair needs once the Take has ended.
    struct Finished: Sendable {
        var metadata: TakeMetadata
        var folders: [DestinationKind: URL]
        var access: DriveAccess?
        var signal: TakeSignal
        /// Copies Stop gave up on (#320): their files are left as they are, and Repair doesn't touch them.
        var abandoned: Set<DestinationKind> = []
        /// The Show with the Take's end written into it, when the finish was given one (`FinishInput.showEnd`).
        var show: Show?
        /// The Drive Copy's writer, when Stop gave up on it: it may still be writing (#916).
        var abandonedDriveWriter: TakeWriter?
    }

    /// What the finish writes into the Show once the Take's files are final, so the main thread does none of that file work
    /// (#652): a snapshot of the Show, the names typed and when the Take ended, and how to write them.
    struct ShowEnd: Sendable {
        var show: Show
        var names: [Int: String]
        var date: Date
        var write: @Sendable (Show, [Int: String], Date, Set<DestinationKind>) -> Show
        /// Rewrites the Show's report and Reaper project in every Copy but those skipped.
        var reports: @Sendable (Show, Set<DestinationKind>) -> Void
    }

    /// How long Stop waits for each Copy's writer before giving it up (#320). Nil waits for ever.
    var stopTimeout: Duration?
    /// Drive only: how long an inline Stop, which holds the main thread, waits for a standby it told to stop after the Drive,
    /// when less than this is left of `stopTimeout` (#602).
    nonisolated static let standbyStopTimeout: Duration = .seconds(2)

    /// The open Show, which gains a Drive folder when the Drive joins.
    private(set) var show: Show
    private(set) var metadata: TakeMetadata
    private var levels: TakeLevels
    private(set) var copies: [CopyRecord] = []
    /// Called when any Copy's writer fails (on the main actor), so the owner can end the Take once none is left.
    /// A Copy's writer failed: which Copy, and the error (for crash reports, #1026). Called on the main actor.
    var onCopyFailed: (DestinationKind, any Error) -> Void = { _, _ in }

    /// Drive only (#196, ADR 0006): the Device's standby, which holds the last seconds of the Take in memory and stands
    /// in for the Drive once it is lost. Nil for a Take with two Copies.
    private var standby: Standby?
    /// Drive only (#196, ADR 0006): the Take was started to be written to the Drive alone.
    let driveOnly: Bool
    /// The Device chosen (#805): the Take was started to be written to the Device alone, by choice.
    let deviceOnly: Bool
    /// How long the Drive's writer may go without writing while audio arrives before it counts as lost (a pulled
    /// Drive can hang rather than fail).
    var driveStallLimit: Duration = .seconds(2)
    /// The Drive writer's frames when it was last seen moving, and when.
    private var driveProgress: (frames: Int, at: ContinuousClock.Instant)?

    struct Standby {
        let folder: URL
        let feed: CopyFeed
        let writer: TakeWriter
        let sinks: [StandInSink]
        /// Where the stand-in starts, once the Drive is lost.
        var start: Int?
        /// One length for the coverage and the stand-in's `end`: a standby Stop gave up on may still be writing, so it is what
        /// its headers committed (#664).
        var written: Int { writer.wasAbandoned ? writer.framesKept : writer.framesWritten }
    }

    private let capture: Capture
    /// A Drive attach is under way off the main actor (#814), and its cancel switch.
    private(set) var isAttaching = false
    private var attachCancel = AttachCancel()
    /// Set when the finish snapshot is taken: no Drive joins after it.
    private var attachClosed = false
    private let stems: [StemSpec]
    private let info: StemWriter.Info
    private let makeStem: (URL, StemWriter.Info, _ resumingAt: UInt64?) throws -> any StemSink
    private let freeSpace: (URL) -> Int64
    /// Which volume a folder is on (#992), so Copies on one volume count against its free space together. Nil for every
    /// folder (`SharedVolumeAvailability` off) counts each Copy alone.
    private let volume: (URL) -> VolumeID?

    /// Opens the Stems in each of `folders` (one per Copy, keyed by its kind), writes `Take.json` there
    /// and starts capturing. `drive` is the access held for the Drive Copy, when there is one.
    init(
        show: Show, folders: [DestinationKind: URL], drive: DriveAccess?, metadata: TakeMetadata, stems: [StemSpec],
        info: StemWriter.Info, capture: Capture, preRollFrames: Int = 0,
        makeStem: @escaping (URL, StemWriter.Info, _ resumingAt: UInt64?) throws -> any StemSink,
        freeSpace: @escaping (URL) -> Int64, driveOnly: Bool = false, deviceOnly: Bool = false, preparedDrive: PreparedDrive? = nil,
        pressPosition: Int? = nil, volume: @escaping (URL) -> VolumeID? = { _ in nil }
    ) throws {
        // A prepared Drive is the one source of the Drive's folder and access (#914).
        precondition(preparedDrive == nil || !deviceOnly, "a prepared Drive for a Take kept off the Drive")
        var folders = folders
        var drive = drive
        if let preparedDrive {
            folders[.drive] = preparedDrive.folder
            drive = preparedDrive.access
        }
        self.show = show
        var metadata = metadata
        // Every Copy's Take.json says the Take is Drive only, so one left on the Device can be found and moved (#630).
        if driveOnly { metadata.driveOnly = true }
        self.metadata = metadata
        levels = TakeLevels(channelCount: capture.channelCount)
        self.stems = stems
        self.info = info
        self.capture = capture
        self.makeStem = makeStem
        self.freeSpace = freeSpace
        self.volume = volume
        self.driveOnly = driveOnly
        self.deviceOnly = deviceOnly

        // One writer per Copy, each draining its own ring, so a slow Drive never holds up the Device.
        // With Pre-roll each Copy waits for the real-time thread's first block, then writes the Pre-roll
        // before the live audio.
        let head: (() -> [[Float]]?)? = (preRollFrames > 0 || pressPosition != nil) && capture.preRoll != nil
            ? { [capture] in
                let start = capture.preRollStart.load(ordering: .acquiring)
                guard start >= preRollFrames, let buffer = capture.preRoll else { return nil }
                // From the press minus Pre-roll (#915): the Take's frame 0. The buffer's writer must never overtake the
                // read, so the last second it holds is left alone; what lies before that is silence, recorded as a Gap.
                let wanted = (pressPosition ?? start) - preRollFrames
                let oldest = start - (buffer.capacity - capture.framesPerSecond)
                let from = max(wanted, oldest, 0)
                guard from < start else { return nil }
                return buffer.read(frames: from..<start)
            } : nil
        var records: [CopyRecord] = []
        precondition(DestinationKind.allCases.count <= capture.feeds.count, "more Copy kinds than Capture feeds")
        // Each Copy's feed, paired with its kind in order: Capture's feeds, like the kinds, put the Device first.
        let feeds = Dictionary(uniqueKeysWithValues: zip(DestinationKind.allCases, capture.feeds))
        // Drive only, with a Drive: the Device's ring feeds the standby, which writes nothing until the Drive is lost.
        let standingBy = driveOnly && folders[.device] != nil && folders[.drive] != nil
        if standingBy {
            let held = Int(Double(info.sampleRate) * Self.standbySeconds)
            // An unrecorded USB Channel is never stood in for, so it holds nothing.
            let sinks = stems.map { StandInSink(heldFrames: $0.isRecorded ? held : 1) }
            let feed = feeds[.device]!
            let writer = TakeWriter(feed: feed, stems: sinks, commitInterval: info.sampleRate * 2, onFailure: { [weak self, capture] error in
                capture.stopFeeding(feed)
                Task { @MainActor in self?.onCopyFailed(.device, error) }
            }, head: head)
            standby = Standby(folder: folders[.device]!, feed: feed, writer: writer, sinks: sinks)
        }
        for kind in DestinationKind.allCases where !(standingBy && kind == .device) {
            guard let folder = folders[kind] else { continue }
            let feed = feeds[kind]!
            // A Drive prepared before the session has its Stems and `Take.json` already, made off the main actor (#914).
            var sinks: [any StemSink] = []
            if kind == .drive, let preparedDrive {
                sinks = preparedDrive.sinks
            } else {
                try StemSpec.appendSinks(
                    for: stems, to: &sinks, open: { _, spec in try makeStem(folder.appending(path: spec.file), spec.info(from: info), nil) },
                    unrecorded: { _ in DiscardingSink() })
                try metadata.write(to: folder)
            }
            records.append(CopyRecord(
                kind: kind, folder: folder, feed: feed,
                writer: makeWriter(kind: kind, feed: feed, stems: sinks, head: head),
                access: kind == .drive ? drive : nil))
        }
        for record in records {
            capture.begin(record.feed, joinedAt: head == nil ? 0 : nil)
            record.writer.start()
        }
        if let standby {
            capture.begin(standby.feed, joinedAt: head == nil ? 0 : nil)
            standby.writer.start()
        }
        copies = records
        capture.startCapturing(copies: folders.count, preRollFrames: head == nil ? 0 : preRollFrames, pressPosition: head == nil ? nil : pressPosition)
    }

    /// How much of the Take the standby holds: the Drive's ring (4 s), the time to notice it is lost and a margin.
    nonisolated static let standbySeconds = 10.0

    /// Places a Marker at the Take's current sample position (frames written so far), in every Stem
    /// of every Copy and in `Take.json`.
    @discardableResult
    func addMarker(named name: String? = nil) -> TakeMetadata.Marker {
        let marker = TakeMetadata.Marker(
            position: capture.takeFrameCount, name: name.map { NameLimit.cut($0) } ?? metadata.nextMarkerName, origin: .operator)
        metadata.markers.append(marker)
        // Take.json first: it's written whole and atomically, so a Marker survives even if the Stems'
        // next header commit never happens.
        writeMetadata()
        for copy in copies { copy.writer.setMarkers(stemMarkers + copy.earlierDropCues) }
        standby?.writer.setMarkers(stemMarkers)
        return marker
    }

    /// Logs a gain change on the Mixer at the Take's current sample position, in `Take.json` of every Copy, with a
    /// Marker named `markerName` there (not a cue in the Stems: only the operator's Markers are).
    func logGainChange(_ change: TakeMetadata.GainChange, markerName: String) {
        var change = change
        change.position = capture.takeFrameCount
        metadata.gainChanges = (metadata.gainChanges ?? []) + [change]
        metadata.markers.append(.init(position: capture.takeFrameCount, name: markerName, origin: .gain))
        writeMetadata()
    }

    /// The name of USB Channel `usbChannel` in this Take ("Kick", or "USB 01").
    func channelName(_ usbChannel: Int) -> String? {
        metadata.usbChannels.first { $0.usbChannel == usbChannel }?.name
    }

    /// Logs that the Mixer re-patched a USB Channel (#21), at the Take's current sample position, with a Marker in
    /// `Take.json` and in every Stem's cue points. Touches no audio: the Stem goes on with the new Source.
    ///
    /// A re-patch of the same USB Channel within a second of the last one (stepping the desk's source selector) only
    /// moves that change on to the new Source, so a sweep is one change and one Marker.
    ///
    /// `from` and `to` are the Mixer's raw names, which `routingChanges` keeps. The Marker's name shows them through `shown`
    /// (`Source.displayName`, #1386); a merge finds the earlier Marker by the same rule.
    func logRoutingChange(usbChannel: Int, from: String, to: String, shown: (String) -> String = { $0 }) {
        let position = capture.takeFrameCount
        var changes = metadata.routingChanges ?? []
        if let last = changes.lastIndex(where: { $0.usbChannel == usbChannel }),
           position - changes[last].position < metadata.sampleRate,
           let marker = metadata.markers.lastIndex(where: {
               $0.origin == .routing && $0.position == changes[last].position
                   && $0.name == RoutingChangeNotice.markerName(usbChannel: usbChannel, from: shown(changes[last].from), to: shown(changes[last].to))
           }) {
            changes[last].to = to
            metadata.markers[marker].name = RoutingChangeNotice.markerName(usbChannel: usbChannel, from: shown(changes[last].from), to: shown(to))
        } else {
            changes.append(.init(position: position, usbChannel: usbChannel, from: from, to: to))
            metadata.markers.append(.init(position: position, name: RoutingChangeNotice.markerName(usbChannel: usbChannel, from: shown(from), to: shown(to)),
                                          origin: .routing))
        }
        metadata.routingChanges = changes
        writeMetadata()
        for copy in copies { copy.writer.setMarkers(stemMarkers + copy.earlierDropCues) }
        standby?.writer.setMarkers(stemMarkers)
    }

    /// Logs that a Mixer renamed a Source, at the Take's current sample position, in `Take.json` of every
    /// Copy. Touches no audio and no Stem.
    func logRename(usbChannel: Int, from: String, to: String) {
        metadata.renames = (metadata.renames ?? []) + [.init(position: capture.takeFrameCount, usbChannel: usbChannel, from: from, to: to)]
        writeMetadata()
    }

    /// Renames the operator Marker at `index` (counting operator Markers only, in the order of
    /// `Recorder.takeMarkers`), in `Take.json` and in the Stems' cue labels.
    func renameMarker(at index: Int, to name: String) -> MarkerRename {
        let name = NameLimit.cut(name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !name.isEmpty else { return .emptyName }
        guard let place = metadata.place(ofOperatorMarker: index) else { return .noSuchMarker }
        metadata.markers[place].name = name
        writeMetadata()
        for copy in copies { copy.writer.setMarkers(stemMarkers + copy.earlierDropCues) }
        standby?.writer.setMarkers(stemMarkers)
        return .renamed
    }

    /// A writer's state: `running` while it writes, `.full` once it was stopped cleanly for low space (#560), else `.interrupted`.
    private static func state(of writer: TakeWriter, running: CopyState) -> CopyState {
        guard writer.hasFailed else { return running }
        return writer.wasRetiredForSpace ? .full : .interrupted
    }

    /// How `kind`'s Copy is doing. A Copy that never started is missing.
    func status(_ kind: DestinationKind) -> CopyState {
        if kind == .device, let standby, standby.start != nil { return Self.state(of: standby.writer, running: .recording) }
        guard let copy = copies.first(where: { $0.kind == kind }) else { return .missing }
        return Self.state(of: copy.writer, running: .recording)
    }

    /// Copies of the running Take (#550), from each Copy's status.
    var takeCopies: TakeCopies {
        TakeCopies(isRunning: true, isDriveOnly: driveOnly, isDeviceOnly: deviceOnly) { kind in
            if kind == .device, let standby {
                if standby.start == nil { return .standingBy }
                return Self.state(of: standby.writer, running: .standingIn)
            }
            return status(kind)
        }
    }

    /// How many places in the Take lost audio (one Dropout Marker each).
    var dropoutCount: Int { metadata.dropoutCount }

    /// Whether every Copy's writer has failed, so there is nowhere left to record.
    var allFailed: Bool {
        // A Drive only Take's standby can still stand in for the Drive.
        if let standby, !standby.writer.hasFailed { return false }
        return !copies.isEmpty && copies.allSatisfy { $0.writer.hasFailed }
    }

    /// What each Copy holds so far, from its writer: the one source of Gaps and Dropouts (#441). A Copy that failed,
    /// retired or never joined stopped early, so it lacks everything past where it got to.
    private var coverage: CopyCoverage { Self.coverage(copies: copies, standby: standby) }

    nonisolated private static func coverage(copies: [CopyRecord], standby: Standby?) -> CopyCoverage {
        var all = copies.map { copy in
            CopyCoverage.Copy(
                // A Drive that went away may have lost what it wrote since its last commit (#595); a Device keeps it.
                kind: copy.kind, written: copy.kind == .drive ? copy.writer.framesKept : copy.writer.framesWritten,
                dropped: copy.earlierDropped + copy.writer.dropouts,
                silence: copy.gaps, stoppedEarly: copy.writer.hasFailed || copy.writer.neverJoined)
        }
        // Drive only: the standby holds the audio from where its stand-in starts, and nothing before.
        if let standby {
            let start = standby.start ?? Int.max
            let written = standby.written
            all.insert(CopyCoverage.Copy(
                // A standby records nothing before it stands in, so it has lost no audio there: an input interruption it shared
                // with the Drive before that is the Drive's Dropout alone (#903).
                kind: .device, written: standby.start == nil ? 0 : written,
                dropped: standby.writer.dropouts.map { $0.clamped(to: start..<Int.max) }.filter { !$0.isEmpty },
                silence: [0..<min(start, written)],
                stoppedEarly: standby.start == nil || standby.writer.hasFailed || standby.writer.neverJoined), at: 0)
        }
        return CopyCoverage(all)
    }

    /// Stretches written as silence in any Copy, as `Take.json` records them. With `takeEnd`, a Copy that stopped
    /// early is missing everything from where it stopped to there.
    func gaps(takeEnd: Int? = nil) -> [TakeMetadata.Gap] { Self.gaps(copies: copies, standby: standby, takeEnd: takeEnd) }

    nonisolated private static func gaps(copies: [CopyRecord], standby: Standby?, takeEnd: Int?) -> [TakeMetadata.Gap] {
        // A Drive only Take has no Device Copy to have Gaps in: the standby only stands in.
        coverage(copies: copies, standby: standby).gaps(takeEnd: takeEnd).filter { standby == nil || $0.copy != .device }
    }

    /// The folders `checkDestinations` reads the free space of: each healthy Copy, and a standing-in standby.
    var spaceFolders: [URL] {
        var folders = copies.filter { !$0.writer.hasFailed }.map(\.folder)
        if let standby, standby.start != nil, !standby.writer.hasFailed { folders.append(standby.folder) }
        return folders
    }

    /// Looks for a Destination that has become available since the Take started. A Drive that appears
    /// joins the running Take: its Stems start with silence up to the join point, which is recorded as
    /// a Gap in `Take.json` on both Copies. A Drive Copy that failed rejoins the same way when its
    /// Destination comes back. A Copy that is low on space retires; when the last healthy one is, this
    /// returns `.outOfSpace` and leaves the Take running for the caller to finish.
    ///
    /// `drive` is asked only when a Drive could join or rejoin, and each access it returns is either
    /// kept for the Take or released here.
    ///
    /// `freeSpace` replaces the session's own free-space reads with ones taken beforehand (off the main thread, #814);
    /// a folder it doesn't know falls back to the session's.
    func checkDestinations(
        drive: () -> DriveAccess?, freeSpace readFree: ((URL) -> Int64)? = nil, volume readVolume: ((URL) -> VolumeID?)? = nil
    ) -> Check {
        let freeSpace = readFree ?? self.freeSpace
        // Keep 60 s of audio free on each Destination. A Copy that's short stops cleanly while another
        // has room; when the last healthy one is short the Take finalizes, before anything fills.
        let reserve = SpaceReserve(channelCount: metadata.recordedChannelCount, sampleRate: info.sampleRate)
        // Copies on one volume (#992), a Drive folder on the Device itself, drain it together: each keeps its reserve there.
        let writers = SharedVolume.writers(spaceFolders, volume: readVolume ?? volume)
        func isLow(_ folder: URL) -> Bool { reserve.isLow(free: freeSpace(folder), writers: writers[folder] ?? 1) }
        let healthy = copies.filter { !$0.writer.hasFailed }
        let low = healthy.filter { isLow($0.folder) }
        if !low.isEmpty {
            var retiring = low
            if low.count == healthy.count {
                // All short only because they share a volume: one of them alone still has room for its own reserve. The
                // first such (the Device) records on and the rest retire, so the volume drains at one Copy's rate. Where
                // none has room alone, the Take ends, as before.
                guard let keep = healthy.first(where: { !reserve.isLow(free: freeSpace($0.folder)) }) else { return .outOfSpace }
                retiring = low.filter { $0.kind != keep.kind }
            }
            for copy in retiring {
                capture.stopFeeding(copy.feed)
                copy.writer.retire()
            }
        }
        if let standby {
            // A stand-in keeps the Device's space reserve like a Copy: short of it, it stops cleanly; when the Drive
            // is gone too, the Take ends.
            if standby.start != nil, !standby.writer.hasFailed, isLow(standby.folder) {
                if healthy.isEmpty { return .outOfSpace }
                capture.stopFeeding(standby.feed)
                standby.writer.retire()
            }
            standInIfDriveLost()
        } else {
            let driveCopy = copies.first { $0.kind == .drive }
            if driveCopy == nil, let access = drive() {
                attachDrive(access, replacing: nil)
            }
            if let driveCopy, driveCopy.writer.isFinished, driveCopy.writer.hasFailed, let access = drive() {
                attachDrive(access, replacing: driveCopy)
            }
        }
        collectDropouts()
        persistGaps()
        return .carryOn
    }

    /// Adds the windows the meter read to the Take's levels. Written into `Take.json` when the Take finishes.
    func accumulate(_ windows: [ChannelLevel]) {
        levels.add(windows)
    }

    /// Stops capturing, waits until every Stem is written and finalized and records the Gaps.
    /// A Copy that failed during the Take doesn't make this throw.
    func finish() -> Finished {
        let finished = Self.finish(finishInput())
        adopt(finished)
        return finished
    }

    /// The snapshot `finish` works on (see `FinishInput` for when to take it).
    func finishInput() -> FinishInput {
        // No Drive joins after this snapshot: one under way is canceled, and its Copy never joins (#814).
        attachClosed = true
        cancelAttach()
        return FinishInput(capture: capture, copies: copies, standby: standby, standInFiles: standInFiles, metadata: metadata, levels: levels,
                           stopTimeout: stopTimeout, takeJson: takeJson)
    }

    /// Writes what `finish(_:)` came to back into the session.
    func adopt(_ finished: Finished) {
        metadata = finished.metadata
    }

    /// What `finish` works on, copied out of the session so the join and the file writes need no main actor (#652).
    /// A snapshot: take it after the last `accumulate`, after `Recorder` has dropped the session and canceled the
    /// destination checks (a late `attachDrive` or stand-in would be missing from it), and change nothing on the session
    /// until `finish()` writes the metadata back.
    struct FinishInput: Sendable {
        let capture: Capture
        let copies: [CopyRecord]
        let standby: Standby?
        /// Starts the stand-in when the Drive is lost at Stop (#602).
        let standInFiles: StandInFiles
        var metadata: TakeMetadata
        let levels: TakeLevels
        let stopTimeout: Duration?
        /// The writers of `Take.json` during the Take, closed before the final write so none lands after it (#914).
        let takeJson: TakeJsonWriters
        /// The Show's end-of-Take writes, made after the Take's own (#652); `Recorder` fills it in.
        var showEnd: ShowEnd?
        /// Wait for a Destination that is slow but still writing, abandoning only one that has stopped (#817). Off for the
        /// inline finish, which holds the main thread.
        var progressBased = false
        /// Told how much audio the Drive still has to write, while a progress-based finish waits.
        var progress: FinishProgress?
    }

    nonisolated static func finish(_ input: FinishInput) -> Finished {
        input.takeJson.close()
        let capture = input.capture, copies = input.copies, levels = input.levels
        var metadata = input.metadata
        capture.stopCapturing()
        // Every writer is told to stop first, then all are waited on against one deadline, so two stuck Copies
        // hold Stop for one timeout, not two (#652). The deadline is taken after every stop request, so each writer
        // still gets the full timeout from its own request (#320). Drive only: a stand-in already writing stops with the Drive; a
        // standby that isn't keeps its audio until the Drive has ended, in case it has to stand in (#602).
        let standsIn = input.standby?.start != nil
        let writers = copies.map(\.writer) + (standsIn ? input.standby.map { [$0.writer] } ?? [] : [])
        for writer in writers { writer.requestStop() }
        let deadline = input.stopTimeout.map(TakeWriter.deadline)
        if input.progressBased, let window = input.stopTimeout {
            let drive = copies.first { $0.kind == .drive }?.writer, rate = metadata.sampleRate
            if drive != nil { input.progress?.setSavingToDrive(true) }
            TakeWriter.waitAll(writers, noProgressFor: window, onPoll: {
                guard let drive, let progress = input.progress else { return }
                let waiting = drive.isFinished || drive.wasAbandoned
                progress.setDriveBacklog(frames: waiting ? 0 : drive.backlogFrames, sampleRate: rate)
                if drive.wasAbandoned { progress.setSavingToDrive(false) }
            })
            // The Drive Copy gave up on is no longer being written; one that finished still has its Take.json to write below.
            if let drive, drive.wasAbandoned { input.progress?.setSavingToDrive(false) }
        } else {
            for writer in writers { writer.waitStopped(until: deadline) }
        }
        let standby = standsIn ? input.standby : input.standby.map { stopStandby($0, after: deadline, input) }
        // A standby is a Copy only if it stood in or its folder is kept: its empty folder isn't one, even if removing it fails.
        var standbyFolder = standby?.folder
        if let standby {
            if let start = standby.start {
                metadata.standIns = [.init(start: start, end: max(start, standby.written))]
            } else if (try? FileManager.default.contentsOfDirectory(atPath: standby.folder.path).isEmpty) == true {
                // The Drive took the whole Take: the Device's Take folder this press made stays empty, so it goes.
                try? FileManager.default.removeItem(at: standby.folder)
                standbyFolder = nil
            }
        }
        // Written to every Take.json below, so a later launch can find the Copy Stop gave up on (#817), and a Drive Copy whose
        // write failed: its Stems may end before the committed count its tail Gap starts at (#854).
        let abandonedKinds = copies.filter { $0.writer.wasAbandoned || ($0.kind == .drive && $0.writer.hasFailed && !$0.writer.wasRetiredForSpace) }.map(\.kind)
        if !abandonedKinds.isEmpty { metadata.abandonedCopies = abandonedKinds.sorted { $0.rawValue < $1.rawValue } }
        collectDropouts(&metadata, copies: copies, standby: standby)
        // Levels are kept per captured channel; Take.json lists only the recorded ones, by USB Channel number. A stereo
        // pair's one listing covers both its channels (#1245).
        for index in metadata.usbChannels.indices {
            let first = metadata.usbChannels[index].usbChannel - 1
            guard let summary = levels.summary(of: first..<first + (metadata.usbChannels[index].channels ?? 1)) else { continue }
            metadata.usbChannels[index].peakDbfs = summary.peakDbfs
            metadata.usbChannels[index].averageDbfs = summary.averageDbfs
        }
        writeMetadata(metadata, copies: copies, standby: standby)
        // A Take whose Copies were never fed a first block is empty, not missing everything.
        persistGaps(&metadata, copies: copies, standby: standby, takeEnd: capture.awaitingFirstBlock ? 0 : capture.takeFrameCount)
        var folders: [DestinationKind: URL] = [:]
        folders[.device] = standbyFolder
        for copy in copies { folders[copy.kind] = copy.folder }
        let abandoned = Set(copies.filter { $0.writer.wasAbandoned }.map(\.kind))
            // A stand-in the Device stalled on is a Device Copy Stop gave up on too (#664).
            .union(standby.map { $0.start != nil && $0.writer.wasAbandoned ? [DestinationKind.device] : [] } ?? [])
        // A Copy Stop gave up on may hang on any file operation, so the Show is left alone there (#652).
        let show = input.showEnd.map { end -> Show in
            let written = end.write(end.show, end.names, end.date, abandoned)
            end.reports(written, abandoned)
            return written
        }
        return Finished(
            metadata: metadata, folders: folders, access: copies.lazy.compactMap(\.access).first,
            signal: TakeSignal(recorded: metadata.recordedChannelCount, withSignal: levels.channelsWithSignal(), loudest: levels.loudest(),
                               usbChannelsWithSignal: levels.usbChannelsWithSignal()),
            abandoned: abandoned, show: show,
            abandonedDriveWriter: copies.first { $0.kind == .drive && $0.writer.wasAbandoned }?.writer)
    }

    /// Drive only: stops a standby that wasn't writing at Stop, once the Drive has finished or been given up. If the Drive lost
    /// audio the standby still holds, the stand-in is started first, so its writer writes it as it stops (#602).
    /// `driveDeadline` is `stopTimeout` from the Drive's stop request.
    nonisolated private static func stopStandby(_ standby: Standby, after driveDeadline: DispatchTime?, _ input: FinishInput) -> Standby {
        var standby = standby
        if !input.capture.awaitingFirstBlock, let drive = input.copies.first(where: { $0.kind == .drive }),
           drive.writer.hasFailed || drive.overflowed {
            // A Drive that failed at once can leave the standby still taking the last audio into memory: wait until it has it all.
            let ring = standby.feed.ring
            while ring.consumedFrames < ring.totalWrittenFrames, driveDeadline.map({ .now() < $0 }) ?? true { Thread.sleep(forTimeInterval: 0.002) }
            let start = input.standInFiles.start(for: drive, heldBy: standby)
            if start < standby.writer.framesWritten { input.standInFiles.standIn(&standby, from: start) }
        }
        standby.writer.requestStop()
        if input.progressBased, let window = input.stopTimeout {
            TakeWriter.waitAll([standby.writer], noProgressFor: window)
        } else {
            standby.writer.waitStopped(until: driveDeadline.map { max($0, TakeWriter.deadline(standbyStopTimeout)) })
        }
        // A stand-in that couldn't be written at all (a full Device) isn't one: nothing is listed, and nothing of it stays.
        if let start = standby.start, standby.writer.hasFailed, !standby.writer.wasAbandoned {
            let folder = StandInFiles.folder(of: standby, from: start)
            let hasAudio = input.standInFiles.stems.contains {
                ((try? StemFile.inspect(folder.appending(path: $0.file)))?.framesOnDisk ?? 0) > 0
            }
            if !hasAudio {
                try? FileManager.default.removeItem(at: folder)
                standby.start = nil
            }
        }
        return standby
    }

    // MARK: - Drive join and rejoin

    /// Cancels the Drive attach under way, if any: its file work stops between Stems, and what it made is cleaned up
    /// (a first join removes its Take folder; a rejoin keeps the failed Copy's own files, closed). Nothing under way:
    /// does nothing, and the next attach is not born canceled.
    func cancelAttach() {
        if isAttaching { attachCancel.cancel() }
    }

    /// What the Drive needs now: a first join when the Take has no Drive Copy, a rejoin when it failed and has finished.
    /// A Drive only Take's standby stands in for the Drive instead.
    private enum DriveNeed {
        case join
        case rejoin(CopyRecord)
    }

    private var driveNeed: DriveNeed? {
        guard standby == nil else { return nil }
        guard let driveCopy = copies.first(where: { $0.kind == .drive }) else { return .join }
        return driveCopy.writer.isFinished && driveCopy.writer.hasFailed ? .rejoin(driveCopy) : nil
    }

    /// Whether a Drive could join or rejoin now (so asking for it is worth a thread).
    var wantsDrive: Bool { !attachClosed && !isAttaching && driveNeed != nil }

    /// What the file work of a Drive join or rejoin needs, copied out of the session so it can run off the main actor
    /// (#814). The Stems are made on a slow stick: 18 files took 12 s on the one that stuttered.
    private struct DriveAttachJob: @unchecked Sendable {
        let old: CopyRecord?
        var show: Show
        let metadata: TakeMetadata
        let stems: [StemSpec]
        let info: StemWriter.Info
        let makeStem: (URL, StemWriter.Info, _ resumingAt: UInt64?) throws -> any StemSink
        let freeSpace: (URL) -> Int64
        let reserve: SpaceReserve
        let cancel: AttachCancel
        /// Which volume a folder is on, and the folders of the Copies already writing (#992): a Drive on their volume joins
        /// only with room for all of their reserves.
        var volume: (URL) -> VolumeID? = { _ in nil }
        var alongside: [URL] = []
        /// False for the job that starts a Take (#914): it never writes the Device's `Show.json`.
        var writesDeviceShow = true

        /// Whether the Drive at `folder` lacks room for the reserve: its own, and that of each Copy already writing to its
        /// volume (#992), so a Drive folder on the Device joins only with room for both.
        func isShort(_ folder: URL) -> Bool {
            reserve.isLow(free: freeSpace(folder), writers: SharedVolume.writers(joining: folder, alongside: alongside, volume: volume))
        }
    }

    /// What the file work made, for the wiring on the main actor to take up.
    struct PreparedDrive: @unchecked Sendable {
        let show: Show
        let folder: URL
        let sinks: [any StemSink]
        let counts: [UInt64]?
        let access: DriveAccess
    }

    private struct AttachCanceled: Error {}

    private func attachJob(replacing old: CopyRecord?, cancel: AttachCancel) -> DriveAttachJob {
        DriveAttachJob(
            old: old, show: show, metadata: metadata, stems: stems, info: info, makeStem: makeStem, freeSpace: freeSpace,
            reserve: SpaceReserve(channelCount: metadata.recordedChannelCount, sampleRate: info.sampleRate), cancel: cancel,
            volume: volume, alongside: spaceFolders)
    }

    /// Starts the Drive Copy, or restarts it over `old`, all on this thread (the check that tests and the
    /// synchronous `checkDestinations` use). Both start new Stems in a Take folder under `access` and bring the Copy in
    /// through the same handshake; they differ in where the folder comes from, whether the Stems resume `old`'s and
    /// what happens to `old`'s access.
    private func attachDrive(_ access: DriveAccess, replacing old: CopyRecord?) {
        guard let prepared = Self.prepareDrive(attachJob(replacing: old, cancel: AttachCancel()), access: access) else { return }
        completeDriveAttach(prepared, replacing: old)
    }

    /// Joins or rejoins the Drive with its file work off the main actor (#814): the Stems are made on their own thread,
    /// and only the writer's wiring runs here. Returns whether a Drive Copy joined. At most one attach runs at a time.
    /// `finishInput()` cancels one under way, and a Take that has finished takes no Drive.
    func attachDriveOffMain(drive: @escaping @Sendable () -> DriveAccess?) async -> Bool {
        guard !attachClosed, !isAttaching, let need = driveNeed else { return false }
        let old: CopyRecord? = if case .rejoin(let record) = need { record } else { nil }
        let cancel = AttachCancel()
        attachCancel = cancel
        isAttaching = true
        let job = attachJob(replacing: old, cancel: cancel)
        let prepared = await runOffPool { () -> PreparedDrive? in
            guard !job.cancel.isCanceled, let access = drive() else { return nil }
            return Self.prepareDrive(job, access: access)
        }
        isAttaching = false
        guard let prepared else { return false }
        // Stop came while the Stems were being made, or the Take changed under the join (a standby began standing in, the
        // Copy to rejoin is no longer the Take's): this Copy is not part of the Take. Closing and removing its files is
        // file work, so it leaves the main actor too.
        guard !attachClosed, !cancel.isCanceled, stillNeeds(old) else {
            let job = job
            Task { await runOffPool { Self.discard(prepared, old: old, job: job) } }
            return false
        }
        completeDriveAttach(prepared, replacing: old)
        // The new Copy's Take.json was written from before its Stems existed: bring it up to date.
        writeMetadata()
        collectDropouts()
        persistGaps()
        return true
    }

    /// Whether the Drive Copy this attach was started for is still the one the Take needs.
    private func stillNeeds(_ old: CopyRecord?) -> Bool {
        guard standby == nil else { return false }
        let current = copies.first { $0.kind == .drive }
        guard let old else { return current == nil }
        return current?.writer === old.writer
    }

    /// The file work of a join or rejoin: the Take folder on the Drive, the Stems and (for a first join) `Take.json`.
    /// Touches nothing of the session, so it can run on any thread. Nil when there is no room, the Drive isn't there, a
    /// file failed or the attach was canceled; whatever it had made is cleaned up and the access let go.
    nonisolated private static func prepareDrive(_ job: DriveAttachJob, access: DriveAccess) -> PreparedDrive? {
        var show = job.show
        var madeFolder: URL?
        var sinks: [any StemSink] = []
        do {
            let folder: URL
            if job.old == nil {
                guard !job.cancel.isCanceled else { throw AttachCanceled() }
                guard !job.isShort(access.folder) else { access.end(); return nil }
                // A cancel that came while the stick was answering stops the job before it writes anything.
                guard !job.cancel.isCanceled else { throw AttachCanceled() }
                folder = try show.joinDrive(access.folder, writingDevice: job.writesDeviceShow)
                madeFolder = folder
            } else {
                // The Drive may have come back at a different path (a remount), so find the Take folder
                // under the folder we were just given.
                folder = access.folder
                    .appending(path: show.name, directoryHint: .isDirectory)
                    .appending(path: TakeMetadata.name(take: show.takeCount), directoryHint: .isDirectory)
                guard FileManager.default.fileExists(atPath: folder.path), !job.isShort(folder) else {
                    access.end()
                    return nil
                }
                try show.useDrive(access.folder)
            }
            // Each Stem resumes at its last commit (#595): what was written after it may never have reached the Drive,
            // so it is cut off and left to Repair. A Drive that failed but stayed mounted loses that stretch too, until
            // resuming at the frames really on disk (#602).
            // `fsync` returning doesn't mean a USB Drive's own cache reached the medium (#602): a Drive pulled inside that
            // window can leave a Stem shorter than its last commit, and resuming at the commit would extend it with zeros
            // outside any Gap. Each Stem resumes at what its file really holds if that is less.
            let counts: [UInt64]? = (job.old?.writer.stemFramesKept.enumerated().map { (index, committed) -> UInt64 in
                let spec = job.stems[index]
                // An unrecorded channel has no file. A recorded one that is there but can't be read has nothing to resume.
                guard spec.isRecorded, FileManager.default.fileExists(atPath: folder.appending(path: spec.file).path) else { return committed }
                guard let onDisk = try? StemFile.inspect(folder.appending(path: spec.file)).framesOnDisk else { return 0 }
                return min(committed, onDisk)
            }).map { StemSpec.evenPairs($0, specs: job.stems) }
            try StemSpec.appendSinks(
                for: job.stems, to: &sinks,
                open: { index, spec in
                    if job.cancel.isCanceled { throw AttachCanceled() }
                    return try job.makeStem(folder.appending(path: spec.file), spec.info(from: job.info), counts?[index])
                },
                unrecorded: { index in DiscardingSink(frameCount: counts?[index] ?? 0) })
            if job.cancel.isCanceled { throw AttachCanceled() }
            // A Take folder that was rejoined already has its Take.json.
            if job.old == nil { try job.metadata.write(to: folder) }
            return PreparedDrive(show: show, folder: folder, sinks: sinks, counts: counts, access: access)
        } catch {
            // Close what was opened, so its files are valid; a first join's Take folder goes, a rejoin's stays.
            for sink in sinks { try? sink.finalize() }
            if let madeFolder { try? FileManager.default.removeItem(at: madeFolder) }
            Self.takeBackDriveClaim(job)
            access.end()
            return nil
        }
    }

    /// The Drive's file work for a Take that is about to start, done before its session exists (#914): the Drive's access
    /// (`drive` is asked here, so a stick that is slow to answer holds this thread and not the main actor), the Show and
    /// Take folders on it, the Stems and `Take.json`. `show` has its Take number and Device folder already. Nil when the
    /// Drive isn't there, has no room, a file failed or `cancel` was set; whatever was made is then cleaned up (only the Take
    /// folder this call made, never the Show folder or an earlier Take) and the access let go. Touches nothing else, so it
    /// can run on any thread.
    nonisolated static func prepareDriveStart(
        show: Show, metadata: TakeMetadata, stems: [StemSpec], info: StemWriter.Info,
        makeStem: @escaping (URL, StemWriter.Info, _ resumingAt: UInt64?) throws -> any StemSink,
        freeSpace: @escaping @Sendable (URL) -> Int64, drive: @Sendable () -> DriveAccess?, cancel: AttachCancel,
        alongside: [URL] = [], volume: @escaping @Sendable (URL) -> VolumeID? = { _ in nil }
    ) -> PreparedDrive? {
        guard !cancel.isCanceled, let access = drive() else { return nil }
        let job = DriveAttachJob(
            old: nil, show: show, metadata: metadata, stems: stems, info: info, makeStem: makeStem, freeSpace: freeSpace,
            reserve: SpaceReserve(channelCount: metadata.recordedChannelCount, sampleRate: info.sampleRate), cancel: cancel,
            volume: volume, alongside: alongside, writesDeviceShow: false)
        return prepareDrive(job, access: access)
    }

    /// Drops a prepared Drive the Take will not use (also when the session can't start: it leaves the Drive to its caller) (the deadline came as the job finished, or the session could not
    /// start): the Stems are closed, the Take folder the job made is removed, the access is let go. The Show folder on the
    /// Drive and earlier Takes stay, and no `Show.json` is written.
    nonisolated static func discardDriveStart(_ prepared: PreparedDrive) {
        for sink in prepared.sinks { try? sink.finalize() }
        try? FileManager.default.removeItem(at: prepared.folder)
        prepared.access.end()
    }

    /// A join that finished its file work too late to be part of the Take.
    nonisolated private static func discard(_ prepared: PreparedDrive, old: CopyRecord?, job: DriveAttachJob) {
        for sink in prepared.sinks { try? sink.finalize() }
        if old == nil {
            try? FileManager.default.removeItem(at: prepared.folder)
            takeBackDriveClaim(job)
        }
        prepared.access.end()
    }

    /// `useDrive` writes `Show.json` with "a Drive copy was written" into both Show folders before the Take folder
    /// exists. A first join that comes to nothing writes the Device's back as it was; the empty Show folder on the Drive
    /// stays, as it does for any Show whose Drive Copy was never written.
    nonisolated private static func takeBackDriveClaim(_ job: DriveAttachJob) {
        guard job.old == nil, job.writesDeviceShow, !job.show.driveCopyWritten else { return }
        try? job.show.file.write(to: job.show.folder)
    }

    /// The wiring of a join or rejoin, on the main actor: the writer, the feed and the Copy.
    private func completeDriveAttach(_ prepared: PreparedDrive, replacing old: CopyRecord?) {
        let folder = prepared.folder, sinks = prepared.sinks, counts = prepared.counts
        // The Drive uses its kind's feed. A Drive joins for the first time only beside the Device.
        assert(old != nil || copies.count == 1, "a Drive joining beside more than the Device")
        let feed = old?.feed ?? capture.feeds[DestinationKind.drive.index]
        // The rejoin's own Gap starts where the Stems resume, so earlier Gaps stop there (#595). The old
        // writer's Dropouts stop there too: the Stems still hold them, with their cue points (#604).
        let resume = Int(counts?.min() ?? 0)
        func beforeResume(_ ranges: [Range<Int>]) -> [Range<Int>] {
            ranges.filter { $0.lowerBound < resume }.map { $0.clamped(to: 0..<resume) }
        }
        let earlierGaps = beforeResume(old?.gaps ?? [])
        let earlierDropped = beforeResume(old.map { $0.earlierDropped + $0.writer.dropouts } ?? [])
        let writer = makeWriter(kind: .drive, feed: feed, stems: sinks, markers: stemMarkers + CopyRecord.dropCues(earlierDropped))
        capture.attachMidTake(feed)
        writer.start()
        let record = CopyRecord(
            kind: .drive, folder: folder, feed: feed, writer: writer, earlierGaps: earlierGaps,
            earlierDropped: earlierDropped, access: prepared.access)
        if old == nil { copies.append(record) } else if let i = copies.firstIndex(where: { $0.kind == .drive }) { copies[i] = record }
        old?.access?.end()
        show.adoptDrive(from: prepared.show)
    }

    // MARK: - Helpers

    private func makeWriter(
        kind: DestinationKind, feed: CopyFeed, stems sinks: [any StemSink], head: (() -> [[Float]]?)? = nil, markers: [StemMarker] = []
    ) -> TakeWriter {
        TakeWriter(feed: feed, stems: sinks, commitInterval: info.sampleRate * 2, onFailure: { [weak self, capture] error in
            capture.stopFeeding(feed)
            Task { @MainActor in self?.onCopyFailed(kind, error) }
        }, head: head, markers: markers)
    }

    /// The Markers the Stems carry as cue points. Each writer adds its own Dropout Markers.
    private var stemMarkers: [StemMarker] {
        metadata.stemCueMarkers.map { StemMarker(position: UInt32(clamping: $0.position), label: $0.name) }
    }

    /// The writers that rewrite `Take.json` during the Take, off the main thread (#914).
    private let takeJson = TakeJsonWriters()

    /// How `Take.json` is staged on disk during the Take; tests slow it down.
    var stageTakeJson: @Sendable (Data, URL) throws -> Void = { try $0.write(to: $1) } {
        didSet { takeJson.setStage(stageTakeJson) }
    }

    /// Queues `Take.json` for every Copy, to be written off the main thread: the newest state wins, and `finish` writes the last.
    private func writeMetadata() {
        takeJson.submit(metadata, to: Self.metadataFolders(copies: copies, standby: standby))
    }

    nonisolated private static func metadataFolders(copies: [CopyRecord], standby: Standby?) -> [URL] {
        var folders: [URL] = []
        // A stand-in's Take.json lets a crash mid-Take find it (and Repair it) on the next launch. First, so a Drive that hangs on
        // its own can't leave the stand-in unlisted (#602).
        if let standby, standby.start != nil, !standby.writer.wasAbandoned { folders.append(standby.folder) }
        // A Copy Stop gave up on (set only at Stop) may hang on any file operation: Repair writes its Take.json off the main thread (#652).
        return folders + copies.filter { !$0.writer.wasAbandoned }.map(\.folder)
    }

    nonisolated private static func writeMetadata(_ metadata: TakeMetadata, copies: [CopyRecord], standby: Standby?) {
        for folder in metadataFolders(copies: copies, standby: standby) { try? metadata.write(to: folder) }
    }

    // MARK: - Drive only

    /// How a stand-in starts, for a Drive lost during the Take and one lost at Stop (#602): from where, and into which files.
    /// Copied out of the session, so the finish can start one off the main actor.
    struct StandInFiles: @unchecked Sendable {
        let stems: [StemSpec]
        let info: StemWriter.Info
        let makeStem: (URL, StemWriter.Info, _ resumingAt: UInt64?) throws -> any StemSink

        /// The Take frame a stand-in for `drive` starts at.
        func start(for drive: CopyRecord, heldBy standby: Standby) -> Int {
            // The earliest frame the standby will still hold when its writer next appends: a tenth of a second of margin
            // for the blocks that arrive meanwhile. Audio the Drive lost before that stays a Gap no stand-in covers.
            let held = Int(Double(info.sampleRate) * TakeSession.standbySeconds)
            let newest = standby.sinks.map { Int($0.frameCount) }.max() ?? 0
            // From where the Drive's audio stops being durable. A Drive whose write failed has its Stems cut back to the last
            // header commit at a rejoin (#595), so that is exactly where the stand-in begins: no hand-written copy of the commit
            // interval, which a late commit (a drain of up to a whole Dropout comes before it; a hung `fsync` leaves it there) can
            // undershoot, leaving frames neither on the Drive nor in the stand-in (#602). A Drive that only stalled may yet carry on or
            // fail later, so it starts at the earlier of its last commit and a margin of one commit interval (2 s): the overlap costs
            // nothing; Repair only fills Gaps.
            let durable = drive.writer.hasFailed
                ? drive.writer.framesKept : min(drive.writer.framesWritten - info.sampleRate * 2, drive.writer.committedFrames)
            let lostFrom = min(durable, drive.writer.dropouts.map(\.lowerBound).min() ?? .max)
            return max(lostFrom, newest + info.sampleRate / 10 - held, 0)
        }

        /// The folder a stand-in that starts at Take frame `start` is written to.
        static func folder(of standby: Standby, from start: Int) -> URL {
            standby.folder.appending(path: TakeMetadata.StandIn(start: start, end: start).folderName, directoryHint: .isDirectory)
        }

        /// Has `standby` write everything it holds from Take frame `start` on, and what comes after, to Stems of its own.
        func standIn(_ standby: inout Standby, from start: Int) {
            let folder = Self.folder(of: standby, from: start)
            var startInfo = info
            startInfo.timeReference += UInt64(start)
            // A stereo pair's two stand-ins share one Stem: whichever starts first opens it (#1088).
            var pairs: [String: StereoPairOpener] = [:]
            for (spec, sink) in zip(stems, standby.sinks) where spec.isRecorded {
                let url = folder.appending(path: spec.file)
                let stemInfo = spec.info(from: startInfo)
                let open: () throws -> any StemSink = { [makeStem] in
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    return try makeStem(url, stemInfo, nil)
                }
                if let side = spec.stereoSide {
                    let opener = pairs[spec.file] ?? StereoPairOpener(open: open)
                    pairs[spec.file] = opener
                    sink.standIn(from: start) { try opener.lane(side) }
                } else {
                    sink.standIn(from: start, open: open)
                }
            }
            standby.start = start
        }
    }

    private var standInFiles: StandInFiles { StandInFiles(stems: stems, info: info, makeStem: makeStem) }

    /// Starts the stand-in once the Drive falters: its writer failed, wrote nothing for `driveStallLimit` while audio
    /// arrived (a pulled Drive can hang rather than fail), or its ring overflowed (too slow to keep up).
    /// It reads nothing from the Drive, so a hung Drive can't hold it up (#602).
    func standInIfDriveLost() {
        guard var standby, standby.start == nil, !capture.awaitingFirstBlock,
              let drive = copies.first(where: { $0.kind == .drive }) else { return }
        let written = drive.writer.framesWritten
        let now = ContinuousClock.now
        var stalled = false
        if !drive.writer.hasFailed {
            if let last = driveProgress, last.frames == written {
                stalled = now - last.at >= driveStallLimit && capture.takeFrameCount > written
            } else {
                driveProgress = (written, now)
            }
        }
        // A Drive too slow to keep up drops audio but carries on: the standby stands in for it from the first drop,
        // and the Drive isn't given up, so Repair can fill it later.
        // A Dropout alone isn't a lost Drive: an input interruption gives every Copy one, and the Device had no audio to hold for it (#876).
        guard drive.writer.hasFailed || stalled || drive.overflowed else { return }
        // A stalled Drive isn't given up: one that only paused (waking up, a busy moment) carries on, and Repair fills
        // what it dropped from the stand-in. One that never comes back is abandoned at Stop, which never waits on it
        // longer than `stopTimeout` (#320).
        let start = standInFiles.start(for: drive, heldBy: standby)
        standInFiles.standIn(&standby, from: start)
        self.standby = standby
        metadata.standIns = [.init(start: start, end: start)]
        writeMetadata()
    }

    /// Moves the audio the writers had to drop into `Take.json` as Dropouts (one per Copy and stretch), with
    /// one Dropout Marker at each position where any Copy lost audio.
    private func collectDropouts() {
        if Self.collectDropouts(&metadata, copies: copies, standby: standby) { writeMetadata() }
    }

    /// Whether it found a Dropout it hadn't recorded yet. `finish` writes `Take.json` itself afterwards.
    @discardableResult
    nonisolated private static func collectDropouts(_ metadata: inout TakeMetadata, copies: [CopyRecord], standby: Standby?) -> Bool {
        // Only audio every Copy lacks; a stretch another Copy has is a Gap (see `gaps(takeEnd:)`).
        let found = coverage(copies: copies, standby: standby).dropouts
        guard found != metadata.dropouts else { return false }
        let marked = Set(metadata.dropoutMarkers.map(\.position))
        for position in Set(found.map(\.start)).subtracting(marked).sorted() {
            metadata.markers.append(.init(position: position, name: "Dropout", origin: .dropout))
        }
        metadata.dropouts = found
        return true
    }

    /// Writes the Gaps found so far into `Take.json` in every Copy.
    private func persistGaps(takeEnd: Int? = nil) {
        let gaps = Self.gaps(copies: copies, standby: standby, takeEnd: takeEnd)
        guard gaps != metadata.gaps else { return }
        metadata.gaps = gaps
        writeMetadata()
    }

    nonisolated private static func persistGaps(
        _ metadata: inout TakeMetadata, copies: [CopyRecord], standby: Standby?, takeEnd: Int?
    ) {
        let gaps = gaps(copies: copies, standby: standby, takeEnd: takeEnd)
        guard gaps != metadata.gaps else { return }
        metadata.gaps = gaps
        writeMetadata(metadata, copies: copies, standby: standby)
    }
}

/// What came of renaming a Marker.
public enum MarkerRename: Equatable, Sendable {
    case renamed
    /// No Take is running.
    case notRecording
    /// There is no operator Marker at that index.
    case noSuchMarker
    /// The new name is empty or only whitespace.
    case emptyName
    /// Renaming from files: no Copy could be reached or read, so nothing was renamed.
    case noCopyUpdated
}

/// A switch for a Drive attach under way off the main actor: its file work looks at it between Stems.
final class AttachCancel: @unchecked Sendable {
    private let lock = NSLock()
    private var canceled = false
    func cancel() { lock.withLock { canceled = true } }
    var isCanceled: Bool { lock.withLock { canceled } }
}
