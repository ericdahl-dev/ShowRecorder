import AudioIO
import BroadcastWave
import Destinations
import Foundation
import MixerLink
@testable import Recording
import Testing

/// The running Take's Copies, driven through a real `Capture` with no `AudioIODevice`.
@MainActor
@Suite("Take session")
struct TakeSessionTests {
    let root: URL
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }
    let capture = Capture(channelCount: 1, sampleRate: 48_000)

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "TakeSessionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "Device"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: "Drive"), withIntermediateDirectories: true)
    }

    /// Opened Stems, in order, with the frame count each was asked to resume at.
    final class Opened: @unchecked Sendable {
        var resumes: [UInt64?] = []
    }

    /// Starts a Take on the Device only. `makeStem` wraps the real Stems; `free` is each folder's free space.
    func session(
        withDrive: Bool = false,
        opened: Opened = Opened(),
        wrap: @escaping (URL, StemWriter) -> any StemSink = { _, real in real },
        free: @escaping (URL) -> Int64 = { _ in .max },
        volume: @escaping (URL) -> VolumeID? = { _ in nil },
        sampleRate: Int = 48_000
    ) throws -> TakeSession {
        var show = try Show.create(in: device, drive: withDrive ? drive : nil, on: RecordingTakeTests.showDay)
        let folders = try show.createNextTakeFolder()
        let metadata = TakeMetadata(
            show: show.name, take: show.takeCount, startedAt: RecordingTakeTests.showDay, sampleRate: sampleRate, timeReference: 0,
            usbChannels: [.init(usbChannel: 1, stemFile: "01 USB 01.wav", source: .fallback(usbChannel: 1))])
        let info = StemWriter.Info(sampleRate: sampleRate, description: "", originator: "ShowRecorder", timeReference: 0, originationDate: RecordingTakeTests.showDay)
        return try TakeSession(
            show: show, folders: folders, drive: nil, metadata: metadata,
            stems: [StemSpec(file: "01 USB 01.wav", description: "USB 01")], info: info, capture: capture,
            makeStem: { url, info, resuming in
                opened.resumes.append(resuming)
                return wrap(url, try StemWriter.open(url: url, info: info, resumingAt: resuming))
            },
            freeSpace: free, volume: volume)
    }

    func deliver(_ frames: Int) async throws {
        var samples = [Float](repeating: 0.25, count: frames)
        samples.withUnsafeMutableBufferPointer { buffer in
            var pointer = UnsafePointer(buffer.baseAddress!)
            withUnsafePointer(to: &pointer) {
                capture.receive(AudioBlock(channels: $0, channelCount: 1, frameCount: frames, hostTime: 0))
            }
        }
        try await waitUntil { capture.isDrained }
    }


    @Test("A Drive that appears mid-Take joins with silence up to the join point, recorded as a Gap")
    func driveJoins() async throws {
        let session = try session()
        try await deliver(480)
        let drive = drive
        let check = session.checkDestinations(drive: { DriveAccess(folder: drive) })

        #expect(check == .carryOn)
        #expect(session.copies.map(\.kind) == [.device, .drive])
        #expect(session.status(.drive) == .recording)
        try await deliver(480)
        let finished = session.finish()

        #expect(finished.metadata.gaps == [.init(copy: .drive, start: 0, end: 480)])
        #expect(finished.folders.count == 2)
        let stem = try ParsedStem(contentsOf: finished.folders[.drive]!.appending(path: "01 USB 01.wav"))
        #expect(stem.samples.count == 960)
        #expect(session.show.driveFolder != nil)
    }

    @Test("A running Take's Copies: the Device still recording, a failed Drive interrupted")
    func takeCopiesWhileRunning() async throws {
        let session = try session(withDrive: true, wrap: { url, real in
            url.path.contains("/Drive/") ? FailingStem(real, healthyFrames: 480) as any StemSink : real
        })
        for _ in 0..<2 { try await deliver(480) }
        try await waitUntil { session.status(.drive) == .interrupted }

        #expect(session.takeCopies.isRunning)
        #expect(session.takeCopies[.device] == .recording)
        #expect(session.takeCopies[.drive] == .interrupted)
        _ = session.finish()
    }

    @Test("A Drive is asked for only while it could join or rejoin")
    func driveAskedLazily() async throws {
        let session = try session()
        var asked = 0
        let drive = drive
        _ = session.checkDestinations(drive: { asked += 1; return DriveAccess(folder: drive) })
        #expect(asked == 1)
        // The Drive Copy is healthy: nothing to join or rejoin, so it isn't asked again.
        _ = session.checkDestinations(drive: { asked += 1; return nil })
        #expect(asked == 1)
        _ = session.finish()
    }

    @Test("A Drive too full to take 60 s of audio is released, not joined")
    func fullDriveIsReleased() async throws {
        let drive = drive
        let session = try session(free: { $0.path.hasPrefix(drive.path) ? 0 : .max })
        let released = ReleaseCounter()
        let check = session.checkDestinations(drive: { DriveAccess(folder: drive, stop: { released.increment() }) })
        #expect(check == .carryOn)
        #expect(released.count == 1)
        #expect(session.copies.count == 1)
        _ = session.finish()
    }

    @Test("A Drive Copy that failed rejoins when its Destination comes back, keeping its earlier Gaps and resuming its Stems")
    func driveRejoins() async throws {
        let opened = Opened()
        let session = try session(opened: opened, wrap: { url, real in
            let fresh = url.path.contains("/Drive/") && opened.resumes.last! == nil
            return fresh ? FailingStem(real, healthyFrames: 480) : real
        })
        let drive = drive
        let firstReleased = ReleaseCounter()
        let secondReleased = ReleaseCounter()
        try await deliver(480)
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive, stop: { firstReleased.increment() }) })
        for _ in 0..<4 { try await deliver(480) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }
        // It joined at 480 and failed on its first audio: it has the silence and nothing more.
        let failedAt = Int(session.copies[1].writer.stemFrameCounts[0])
        #expect(failedAt == 480)
        // None of it was committed after the opening commit, so the Stems resume from the start (#595).
        let committed = 0

        let check = session.checkDestinations(drive: { DriveAccess(folder: drive, stop: { secondReleased.increment() }) })

        #expect(check == .carryOn)
        #expect(opened.resumes.last == UInt64(committed))
        #expect(session.status(.drive) == .recording)
        #expect(session.copies.count == 2)
        // The earlier access is let go; the new one is held to the end.
        #expect(firstReleased.count == 1)
        #expect(secondReleased.count == 0)

        let rejoinFrame = capture.takeFrameCount
        try await deliver(480)
        #expect(session.status(.drive) == .recording)
        let finished = session.finish()

        #expect(finished.metadata.gaps == [.init(copy: .drive, start: committed, end: rejoinFrame)])
        #expect(secondReleased.count == 0)
    }

    @Test("A Dropout the Drive recorded before it failed stays in Take.json after it rejoins, with its Marker (#604)")
    func driveRejoinKeepsEarlierDropouts() async throws {
        let opened = Opened()
        let session = try session(withDrive: true, opened: opened, wrap: { url, real in
            let fresh = url.path.contains("/Drive/") && opened.resumes.last! == nil
            return fresh ? FailingStem(real, healthyFrames: 300_000) : real
        })
        let drive = drive
        try await deliver(480)
        try await deliver(200_000)  // more than a ring holds: both Copies drop it
        try await deliver(480)
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        // The Stems resume at the last commit, past the Dropout, so the Dropout is still in the resumed Stems.
        let committed = Int(try #require(opened.resumes.last ?? nil))
        #expect(committed > 200_480)
        try await deliver(480)
        // An operator Marker rewrites every Stem's cue points; the resumed Drive Stem keeps its Dropout cue through it.
        let marker = session.addMarker()
        try await deliver(480)
        let finished = session.finish()

        #expect(finished.metadata.dropouts == [
            .init(copy: .device, start: 480, end: 200_480),
            .init(copy: .drive, start: 480, end: 200_480),
        ])
        #expect(finished.metadata.markers.filter { $0.origin == .dropout } == [.init(position: 480, name: "Dropout", origin: .dropout)])
        let stemURL = finished.folders[.drive]!.appending(path: "01 USB 01.wav")
        #expect(try cuePoints(stemURL) == [
            CuePoint(position: 480, label: "Dropout"), CuePoint(position: UInt32(marker.position), label: marker.name),
        ])
    }

    @Test("A rejoin resumes at the frames really on disk when the file is shorter than its last commit, so the shortfall is a Gap and not zeros (#602)")
    func rejoinResumesAtWhatIsOnDisk() async throws {
        let opened = Opened()
        let session = try session(withDrive: true, opened: opened, wrap: { url, real in
            let fresh = url.path.contains("/Drive/") && opened.resumes.last! == nil
            return fresh ? FailingStem(real, healthyFrames: 300_000) : real
        })
        let drive = drive
        try await deliver(480)
        try await deliver(200_000)
        try await deliver(480)
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }
        // The Drive was pulled inside its own write cache: `fsync` returned for the last commit, yet the file ends before it.
        let committed = session.copies[1].writer.framesKept
        #expect(committed > 150_000)
        let stem = session.copies[1].folder.appending(path: "01 USB 01.wav")
        let handle = try FileHandle(forUpdating: stem)
        try handle.truncate(atOffset: UInt64(StemWriter.dataStart) + 150_000 * 3)
        try handle.close()

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let rejoinFrame = capture.takeFrameCount
        try await deliver(480)
        let finished = session.finish()

        #expect(opened.resumes.last == 150_000, "resumed at what the file really holds, not at the commit")
        #expect(finished.metadata.gaps == [.init(copy: .drive, start: 150_000, end: rejoinFrame)])
    }

    @Test("A Dropout the Drive logged after its last commit is cut off at the rejoin: a Gap in the Drive, still a Dropout of the Device (#604)")
    func driveRejoinCutsOffDropoutPastTheResume() async throws {
        let opened = Opened()
        let session = try session(withDrive: true, opened: opened, wrap: { url, real in
            let fresh = url.path.contains("/Drive/") && opened.resumes.last! == nil
            return fresh ? CommitFailingStem(real, afterFrames: 1_000) : real
        })
        let drive = drive
        try await deliver(480)
        try await deliver(200_000)  // both Copies drop it
        // The Drive's next header commit (after 2 s of audio) fails, so its last commit stays at the start: its Stems
        // keep nothing of the Dropout.
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }
        #expect(!session.copies[1].writer.dropouts.isEmpty)

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        #expect(opened.resumes.last == 0)
        let rejoinFrame = capture.takeFrameCount
        try await deliver(480)
        let finished = session.finish()

        // The Drive's Stems start again from 0, so the stretch is a Gap there, no longer a Dropout of the Drive.
        #expect(finished.metadata.dropouts == [.init(copy: .device, start: 480, end: 200_480)])
        #expect(finished.metadata.gaps == [.init(copy: .drive, start: 0, end: rejoinFrame)])
    }

    @Test("A Drive that fails and rejoins twice keeps a Dropout from before the first rejoin (#604)")
    func driveRejoinsTwiceKeepsEarlierDropouts() async throws {
        let opened = Opened()
        let capture = capture
        let session = try session(withDrive: true, opened: opened, wrap: { url, real in
            let driveOpens = opened.resumes.count - 1
            guard url.path.contains("/Drive/"), driveOpens <= 2 else { return real }
            if driveOpens == 1 { return FailingStem(real, healthyFrames: 300_000) }
            // The second writer fails past its 2 s header commit, so the second rejoin resumes after the first.
            return FailingStem(real, healthyFrames: capture.takeFrameCount - Int(opened.resumes.last! ?? 0) + 120_000)
        })
        let drive = drive
        try await deliver(480)
        try await deliver(200_000)
        try await deliver(480)
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let firstRejoin = capture.takeFrameCount
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let committed2 = Int(try #require(opened.resumes.last ?? nil))
        #expect(committed2 > firstRejoin)
        try await deliver(480)
        let finished = session.finish()

        #expect(opened.resumes.count == 4)
        #expect(finished.metadata.dropouts == [
            .init(copy: .device, start: 480, end: 200_480),
            .init(copy: .drive, start: 480, end: 200_480),
        ])
    }

    @Test("A Drive Copy that fails and rejoins twice keeps every earlier Gap")
    func driveRejoinsTwice() async throws {
        let opened = Opened()
        let capture = capture
        // The first two Drive writers fail: the first on its first audio, the second after 120 000 frames of it, past
        // its 2 s header commit, so the second rejoin resumes after the first rejoin and that earlier Gap is kept (#595).
        let session = try session(opened: opened, wrap: { url, real in
            let driveOpens = opened.resumes.count - 1
            guard url.path.contains("/Drive/"), driveOpens <= 2 else { return real }
            let leadIn = capture.takeFrameCount - Int(opened.resumes.last! ?? 0)
            return FailingStem(real, healthyFrames: leadIn + (driveOpens == 2 ? 120_000 : 0))
        })
        let drive = drive
        try await deliver(480)
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        for _ in 0..<4 { try await deliver(480) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let firstRejoin = capture.takeFrameCount
        for _ in 0..<3 { try await deliver(48_000) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }
        let secondFailedAt = Int(session.copies[1].writer.stemFrameCounts[0])

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let secondRejoin = capture.takeFrameCount
        // The second writer resumes at its last commit: after the first rejoin, before where it failed.
        let committed2 = Int(try #require(opened.resumes.last ?? nil))
        #expect(committed2 > firstRejoin && committed2 < secondFailedAt)
        try await deliver(480)
        #expect(session.status(.drive) == .recording)
        let finished = session.finish()

        #expect(opened.resumes.count == 4)
        // The first writer kept nothing past its opening commit, so the first rejoin's Gap runs from the start and
        // takes in the join Gap before it.
        #expect(finished.metadata.gaps == [
            .init(copy: .drive, start: 0, end: firstRejoin),
            .init(copy: .drive, start: committed2, end: secondRejoin),
        ])
    }

    @Test("The last healthy Copy running low ends the Take; a Copy running low while another has room retires")
    func lowSpace() async throws {
        let drive = drive
        var driveLow = false
        var deviceLow = false
        let session = try session(free: { url in
            (url.path.hasPrefix(drive.path) ? driveLow : deviceLow) ? 0 : .max
        })
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)

        driveLow = true
        #expect(session.checkDestinations(drive: { nil }) == .carryOn)
        #expect(session.status(.drive) == .full, "retired for space, not failed (#560)")
        #expect(session.status(.device) == .recording)

        deviceLow = true
        #expect(session.checkDestinations(drive: { nil }) == .outOfSpace)
        _ = session.finish()
    }

    /// One volume holds the Device and a Drive folder "On My iPad"; `driveVolume` is the Drive's.
    func volume(drive driveVolume: String) -> (URL) -> VolumeID? {
        let drive = drive
        return { url in VolumeID(url.path.hasPrefix(drive.path) ? driveVolume : "internal") }
    }

    @Test("A Drive folder on the Device's own volume (#992): both Copies keep their reserve there, so the Drive retires first and the Device records on to its own", arguments: [44_100, 48_000, 88_200, 96_000])
    func sharedVolumeLowSpace(sampleRate: Int) async throws {
        let reserve = SpaceReserve(channelCount: 1, sampleRate: sampleRate)
        var free = Int64.max
        let session = try session(free: { _ in free }, volume: volume(drive: "internal"), sampleRate: sampleRate)
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)
        #expect(session.status(.drive) == .recording)

        // Room for one Copy's 60 s, not two.
        free = 2 * reserve.bytes - 1
        #expect(session.checkDestinations(drive: { nil }) == .carryOn)
        #expect(session.status(.drive) == .full, "retired for space (#560)")
        #expect(session.status(.device) == .recording)

        // The retired Drive doesn't rejoin while the volume has room for one Copy only.
        try await deliver(480)
        try await waitUntil { session.copies[1].writer.isFinished }
        #expect(session.checkDestinations(drive: { DriveAccess(folder: drive) }) == .carryOn)
        #expect(session.status(.drive) == .full)

        // The Device alone ends the Take at its own reserve, as before.
        free = reserve.bytes - 1
        #expect(session.checkDestinations(drive: { nil }) == .outOfSpace)
        _ = session.finish()
    }

    @Test(
        "An external Drive (another volume), or one whose volume is unknown (a cloud folder, the rule off), behaves as before: each Copy keeps its own reserve",
        arguments: [44_100, 48_000, 88_200, 96_000], [true, false])
    func otherVolumeLowSpace(sampleRate: Int, external: Bool) async throws {
        let reserve = SpaceReserve(channelCount: 1, sampleRate: sampleRate)
        let reading: (URL) -> VolumeID? = external ? volume(drive: "T7") : { _ in nil }
        let session = try session(free: { _ in 2 * reserve.bytes - 1 }, volume: reading, sampleRate: sampleRate)
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)

        #expect(session.checkDestinations(drive: { nil }) == .carryOn)
        #expect(session.status(.drive) == .recording)
        #expect(session.status(.device) == .recording)
        _ = session.finish()
    }

    @Test("A Drive on the Device's volume joins a running Take only with room for both Copies' reserve (#992)", arguments: [44_100, 48_000, 88_200, 96_000])
    func sharedVolumeJoin(sampleRate: Int) async throws {
        let reserve = SpaceReserve(channelCount: 1, sampleRate: sampleRate)
        var free = 2 * reserve.bytes - 1
        let session = try session(free: { _ in free }, volume: volume(drive: "internal"), sampleRate: sampleRate)
        let drive = drive
        try await deliver(480)

        #expect(session.checkDestinations(drive: { DriveAccess(folder: drive) }) == .carryOn)
        #expect(session.status(.drive) == .missing)

        free = 2 * reserve.bytes
        #expect(session.checkDestinations(drive: { DriveAccess(folder: drive) }) == .carryOn)
        #expect(session.status(.drive) == .recording)
        _ = session.finish()
    }

    @Test(
        "An iCloud Drive or File Provider folder on the Device's own volume behaves as before (#992): each Copy keeps its own reserve",
        arguments: [44_100, 48_000, 88_200, 96_000])
    func cloudFolderOnDeviceVolume(sampleRate: Int) async throws {
        let reserve = SpaceReserve(channelCount: 1, sampleRate: sampleRate)
        let drive = drive
        // The Drive folder reads the Device's own volume identifier, but a provider controls it (isUbiquitousItem).
        let reading: (URL) -> VolumeID? = { url in
            VolumeID.ofLocalOnly(url, isLocalOnly: { !$0.path.hasPrefix(drive.path) }, volume: { _ in VolumeID("internal") })
        }
        let session = try session(free: { _ in 2 * reserve.bytes - 1 }, volume: reading, sampleRate: sampleRate)
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)

        #expect(session.checkDestinations(drive: { nil }) == .carryOn)
        #expect(session.status(.drive) == .recording)
        #expect(session.status(.device) == .recording)
        _ = session.finish()
    }

    @Test("An external Drive joins with room for its own reserve, as before", arguments: [44_100, 48_000, 88_200, 96_000])
    func otherVolumeJoin(sampleRate: Int) async throws {
        let reserve = SpaceReserve(channelCount: 1, sampleRate: sampleRate)
        let session = try session(free: { _ in reserve.bytes }, volume: volume(drive: "T7"), sampleRate: sampleRate)
        let drive = drive
        try await deliver(480)

        #expect(session.checkDestinations(drive: { DriveAccess(folder: drive) }) == .carryOn)
        #expect(session.status(.drive) == .recording)
        _ = session.finish()
    }

    @Test("A Copy that is still interrupted at the end is missing everything from where it stopped")
    func gapsAtTakeEnd() async throws {
        let session = try session(wrap: { _, real in FailingStem(real, healthyFrames: 480) })
        for _ in 0..<4 { try await deliver(480) }
        try await waitUntil { session.status(.device) == .interrupted }

        #expect(session.gaps().isEmpty)
        #expect(session.gaps(takeEnd: 1920) == [.init(copy: .device, start: 480, end: 1920)])
        // With every Copy failed capture stops counting, so the Take ends where the frames stopped.
        let takeEnd = capture.takeFrameCount
        #expect(session.status(.drive) == .missing)
        let finished = session.finish()
        #expect(finished.metadata.gaps == [.init(copy: .device, start: 480, end: takeEnd)])
    }

    @Test("A Drive join requested just before the Take stops leaves the whole Take as a Gap in the Drive Copy")
    func driveJoinStillWaitingAtStop() async throws {
        let session = try session()
        try await deliver(480)
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        // No block arrives, so the real-time side never picks the Copy's join frame.
        let takeEnd = capture.takeFrameCount
        let finished = session.finish()

        #expect(takeEnd == 480)
        #expect(finished.metadata.gaps == [.init(copy: .drive, start: 0, end: takeEnd)])
        #expect(finished.metadata.outcome(ofCopy: .drive) == .hasGaps)
    }

    @Test("A Drive rejoin requested just before the Take stops leaves the rest of the Take as a Gap in the Drive Copy")
    func driveRejoinStillWaitingAtStop() async throws {
        let opened = Opened()
        let session = try session(opened: opened, wrap: { url, real in
            let fresh = url.path.contains("/Drive/") && opened.resumes.last! == nil
            return fresh ? FailingStem(real, healthyFrames: 480) : real
        })
        let drive = drive
        try await deliver(480)
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        for _ in 0..<4 { try await deliver(480) }
        try await waitUntil { session.status(.drive) == .interrupted && session.copies[1].writer.isFinished }

        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        let takeEnd = capture.takeFrameCount
        let finished = session.finish()

        // Nothing past the opening commit was kept, so the Gap runs from the start (#595).
        #expect(finished.metadata.gaps == [.init(copy: .drive, start: 0, end: takeEnd)])
    }

    @Test("A Marker lands in Take.json and in the Copy that joins after it")
    func markerReachesJoiningCopy() async throws {
        let session = try session()
        try await deliver(480)
        let marker = session.addMarker()
        #expect(marker.name == "Marker 1")
        #expect(marker.position == 480)
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)
        let finished = session.finish()

        for folder in finished.folders.values {
            let json = try Data(contentsOf: folder.appending(path: "Take.json"))
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            #expect(try decoder.decode(TakeMetadata.self, from: json).markers == [marker])
        }
    }

    @Test("Audio the ring dropped becomes a Dropout in Take.json and a Dropout Marker where it was lost")
    func dropoutRecorded() async throws {
        let session = try session()
        try await deliver(480)
        try await deliver(200_000)  // more than a ring holds: dropped
        try await deliver(480)
        let finished = session.finish()

        #expect(finished.metadata.dropouts == [.init(copy: .device, start: 480, end: 200_480)])
        #expect(finished.metadata.markers == [.init(position: 480, name: "Dropout", origin: .dropout)])
        // The Stem is as long as the Take: the silence is in it, and the Marker is in its cue points.
        let stemURL = finished.folders[.device]!.appending(path: "01 USB 01.wav")
        #expect(try ParsedStem(contentsOf: stemURL).samples.count == 200_960)
        #expect(try cuePoints(stemURL) == [CuePoint(position: 480, label: "Dropout")])
    }

    @Test("Dropout Markers don't count in the operator's Marker numbering")
    func operatorMarkerNumberingSkipsDropouts() async throws {
        let session = try session()
        try await deliver(480)
        try await deliver(200_000)
        try await deliver(480)
        // The writer thread notes the drop a moment after the audio is delivered.
        try await waitUntil { !session.copies[0].writer.dropouts.isEmpty }
        _ = session.checkDestinations(drive: { nil })
        #expect(session.metadata.markers.map(\.origin) == [.dropout])

        let marker = session.addMarker()
        #expect(marker.name == "Marker 1")
        _ = session.finish()
    }

    @Test("Both Copies losing the same stretch is two Dropouts in Take.json but one Marker")
    func bothCopiesOneMarker() async throws {
        let session = try session()
        try await deliver(480)
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)  // the Drive joins
        try await deliver(200_000)  // both rings drop it
        try await deliver(480)
        let finished = session.finish()

        #expect(finished.metadata.dropouts.map(\.copy) == [.device, .drive])
        #expect(Set(finished.metadata.dropouts.map(\.start)).count == 1)
        #expect(finished.metadata.markers.filter { $0.origin == .dropout }.count == 1)
    }

    @Test("Renaming counts operator Markers only: a Dropout Marker is never renamed and never takes an index")
    func renameSkipsDropoutMarkers() async throws {
        let session = try session()
        try await deliver(480)
        try await deliver(200_000)
        try await deliver(480)
        try await waitUntil { !session.copies[0].writer.dropouts.isEmpty }
        _ = session.checkDestinations(drive: { nil })  // collects the Dropout Marker, at 480
        session.addMarker()  // placed later, so it comes after the Dropout Marker in the list

        #expect(session.renameMarker(at: 1, to: "Nope") == .noSuchMarker)
        #expect(session.renameMarker(at: 0, to: "Chorus") == .renamed)
        #expect(session.metadata.markers.map(\.name) == ["Dropout", "Chorus"])
        _ = session.finish()
    }

    @Test("A Drive that joined after a Marker was placed gets the Marker's later rename too")
    func renameReachesAJoinedDrive() async throws {
        let session = try session()
        try await deliver(480)
        session.addMarker()
        let drive = drive
        _ = session.checkDestinations(drive: { DriveAccess(folder: drive) })
        try await deliver(480)  // the Drive joins
        #expect(session.renameMarker(at: 0, to: "Chorus") == .renamed)
        try await deliver(480)
        let finished = session.finish()

        #expect(finished.folders.count == 2)
        for folder in finished.folders.values {
            #expect(try cuePoints(folder.appending(path: "01 USB 01.wav")) == [CuePoint(position: 480, label: "Chorus")], "\(folder.path)")
            let json = try Data(contentsOf: folder.appending(path: "Take.json"))
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            #expect(try decoder.decode(TakeMetadata.self, from: json).markers.map(\.name) == ["Chorus"])
        }
    }
}
