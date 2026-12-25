import AudioIO
import Destinations
import Foundation
import Synchronization
@testable import Recording
import Testing

/// Every change to a Show's files brings its extras (the Show report and the Reaper project) up to date by one rule
/// (#438, #1325): each is written when the License allows it, or when it is already there.
@MainActor
@Suite("One rule for a Show's extras")
struct ShowExtrasRuleTests {
    enum Change: String, CaseIterable, Sendable { case deleteTake, deleteStem, rename, stop, repair, move }
    enum License: String, CaseIterable, Sendable { case free, pro, freeWithExtras }

    let root = FileManager.default.temporaryDirectory.appending(path: "ShowExtrasRuleTests-\(UUID().uuidString)")
    let show = "2026-10-06 Show"
    var report: URL { root.appending(path: "\(show)/Report.html") }
    var project: URL { root.appending(path: "\(show)/\(show).RPP") }
    let stale = "stale"

    func allowance(_ license: License) -> TakeAllowance {
        let pro = license == .pro
        return TakeAllowance(recordedChannels: [1, 2], showReport: pro, reaperExport: pro, namingByHand: pro)
    }

    func take(_ recorder: Recorder, _ audio: FakeAudioDevice, _ allowance: TakeAllowance) async throws {
        try recorder.startTake(allowance: allowance)
        audio.deliver([[0.1], [0.1]])
        try await recorder.stopTake()
        await recorder.waitForRepair()
    }

    func contents(_ file: URL) -> String? { try? String(contentsOf: file, encoding: .utf8) }

    @Test("Each change writes the extras on Pro, rewrites ones already there on Free, and adds none to a Free Show", arguments: Change.allCases, License.allCases)
    func rule(change: Change, license: License) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        let allowance = allowance(license)
        try await take(recorder, audio, allowance)
        try await take(recorder, audio, allowance)
        try? FileManager.default.removeItem(at: report)
        try? FileManager.default.removeItem(at: project)
        if license == .freeWithExtras {
            try stale.write(to: report, atomically: true, encoding: .utf8)
            try stale.write(to: project, atomically: true, encoding: .utf8)
        }

        let allowed = license == .pro
        let showFolder = root.appending(path: show)
        switch change {
        case .deleteTake:
            _ = TakeDeleter.delete(take: 1, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: allowed)
        case .deleteStem:
            _ = StemDeleter.delete(channel: 2, inTake: 2, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: allowed)
        case .rename:
            _ = ChannelRenamer.rename(names: [1: "Kick"], in: [.device: showFolder.appending(path: "Take 02")], allowsProExtras: allowed)
        case .stop:
            try await take(recorder, audio, allowance)
        case .repair:
            recorder.regenerateReportsOffMain(skipping: [])
            await recorder.waitForRepair()
        case .move:
            recorder.regenerateReports()
            await recorder.waitForRepair()
        }

        switch license {
        case .free:
            #expect(contents(report) == nil, "a Show report was added to a Free Show")
            #expect(contents(project) == nil, "a Reaper project was added to a Free Show")
        case .pro, .freeWithExtras:
            #expect(contents(report).map { $0 != stale } == true, "the Show report was not brought up to date")
            #expect(contents(project).map { $0 != stale } == true, "the Reaper project was not brought up to date")
        }
    }

    /// What rewrites a Show's extras before the first Take of a launch, when no Take's allowance is known yet (#1414).
    enum ChangeBeforeTake: String, CaseIterable, Sendable { case cutOffTakeRecovery, repair, move }

    @Test("Before the first Take of a launch, each change follows the same rule: the License's answer now, or extras already there", arguments: ChangeBeforeTake.allCases, License.allCases)
    func ruleBeforeFirstTake(change: ChangeBeforeTake, license: License) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let first = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try first.getReady(audio)
        let allowance = allowance(license)
        try await take(first, audio, allowance)
        try await take(first, audio, allowance)
        first.standDown()
        let showFolder = root.appending(path: show)
        if change == .cutOffTakeRecovery {
            // The app was killed during Take 02: the Show doesn't know it ended, so the next launch finishes it.
            var file = try #require(ShowFile.read(from: showFolder))
            file.lastTakeEndedAt = nil
            try file.write(to: showFolder)
        }
        try? FileManager.default.removeItem(at: report)
        try? FileManager.default.removeItem(at: project)
        if license == .freeWithExtras {
            try stale.write(to: report, atomically: true, encoding: .utf8)
            try stale.write(to: project, atomically: true, encoding: .utf8)
        }

        // The next launch: the License answers before any Take does.
        let allowed = license == .pro
        let next = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay }, extrasAllowed: { allowed })
        switch change {
        case .cutOffTakeRecovery:
            await next.waitForRepair()
        case .repair:
            next.regenerateReportsOffMain(skipping: [])
            await next.waitForRepair()
        case .move:
            next.regenerateReports()
            await next.waitForRepair()
        }

        switch license {
        case .free:
            #expect(contents(report) == nil, "a Show report was added to a Free Show")
            #expect(contents(project) == nil, "a Reaper project was added to a Free Show")
        case .pro, .freeWithExtras:
            #expect(contents(report).map { $0 != stale } == true, "the Show report was not brought up to date")
            #expect(contents(project).map { $0 != stale } == true, "the Reaper project was not brought up to date")
        }
    }

    @Test("Before the first Take of a launch, a recorder given no License answer writes both extras, as when Pro isn't offered")
    func noLicenseAnswerWritesBoth() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let first = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try first.getReady(audio)
        try await take(first, audio, allowance(.free))
        first.standDown()
        try? FileManager.default.removeItem(at: report)
        try? FileManager.default.removeItem(at: project)

        let next = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        next.regenerateReports()
        await next.waitForRepair()

        #expect(contents(report) != nil)
        #expect(contents(project) != nil)
    }

    @Test("A move's rewrite of the extras runs off the main thread, as Stop's and Repair's do (#1325)")
    func moveRewritesOffMain() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try await take(recorder, audio, allowance(.pro))
        let onMain = Mutex<[Bool]>([])
        recorder.reportWriter = { copy, allowed in
            onMain.withLock { $0.append(Thread.isMainThread) }
            Recorder.writeReports(copy, allowed)
        }

        recorder.regenerateReports()
        await recorder.waitForRepair()

        let seen = onMain.withLock { $0 }
        #expect(seen.count == 1, "the Device Copy's extras were rewritten once")
        #expect(!seen.contains(true), "the extras were written on the main thread")
    }

    @Test("A rewrite still waiting when a Take starts isn't made during it, and that Take's Stop brings the change into the report (#320)")
    func waitingRewriteSkippedDuringTake() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try await take(recorder, audio, allowance(.pro))
        let gate = TestGate(), calls = Mutex(0)
        defer { gate.open() }
        recorder.reportWaitLimit = .seconds(300)
        recorder.reportWriter = { copy, allowed in
            if calls.withLock({ $0 += 1; return $0 }) == 1 { gate.wait() }
            Recorder.writeReports(copy, allowed)
        }
        recorder.regenerateReports()
        try await waitUntil { calls.withLock { $0 } == 1 }
        // A move takes Take 01 off the Device; its rewrite waits behind the one held above.
        try FileManager.default.removeItem(at: root.appending(path: "\(show)/Take 01"))
        recorder.regenerateReports()

        try recorder.startTake(allowance: allowance(.pro))
        gate.open()
        await recorder.waitForRepair()
        #expect(calls.withLock { $0 } == 1, "the waiting rewrite was made during the Take")

        audio.deliver([[0.1], [0.1]])
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let after = try #require(contents(report))
        #expect(after.contains("Take 02") && !after.contains("Take 01"), "the Take's Stop didn't bring the report up to date")
    }

    /// What a Take's own Stop doesn't rewrite: the Drive Copy when the Take started without the Drive, and an earlier Show.
    enum LeftOut: String, CaseIterable, Sendable { case driveCopy, earlierShow }

    @Test("A rewrite skipped for a Take is made after it where the Take's Stop doesn't write (#320)", arguments: LeftOut.allCases)
    func skippedRewriteMadeAfterTake(leftOut: LeftOut) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let device = root.appending(path: "Device"), drive = root.appending(path: "Drive")
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let available = DriveSwitch()
        available.folder = drive
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { available.folder.map { DriveAccess(folder: $0) } },
            now: { RecordingTakeTests.showDay }, destinationCheckInterval: nil)
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try await take(recorder, audio, allowance(.pro))
        let gate = TestGate(), calls = Mutex<[String]>([])
        defer { gate.open() }
        recorder.reportWaitLimit = .seconds(300)
        recorder.reportWriter = { copy, allowed in
            if calls.withLock({ $0.append(copy.folder.path); return $0.count }) == 1 { gate.wait() }
            Recorder.writeReports(copy, allowed)
        }
        let onDevice = device.appending(path: show).path, onDrive = drive.appending(path: show).path
        recorder.regenerateReports()
        try await waitUntil { calls.withLock { $0.count } == 1 }
        recorder.regenerateReports()

        switch leftOut {
        case .driveCopy: available.folder = nil
        case .earlierShow: try recorder.endShow()
        }
        try recorder.startTake(allowance: allowance(.pro))
        gate.open()
        await recorder.waitForRepair()
        #expect(calls.withLock { $0 } == [onDevice], "a rewrite was made during the Take")

        audio.deliver([[0.1], [0.1]])
        try await recorder.stopTake()
        await recorder.waitForRepair()
        let after = calls.withLock { $0.dropFirst() }
        #expect(after.contains(onDevice) && after.contains(onDrive), "a skipped rewrite was never made")
    }

    @Test("A queued rewrite holds the Drive open while it writes there: whoever asked for it may have let the Drive go (#1325)")
    func driveOpenDuringRewrite() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let device = root.appending(path: "Device"), drive = root.appending(path: "Drive")
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let opened = RecorderReleaseTests.Ended(), ended = RecorderReleaseTests.Ended()
        let recorder = Recorder(
            deviceFolder: device,
            driveFolder: {
                opened.bump()
                return DriveAccess(folder: drive, stop: { ended.bump() })
            }, now: { RecordingTakeTests.showDay }, destinationCheckInterval: nil)
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try await take(recorder, audio, allowance(.pro))
        #expect(opened.count == ended.count, "the Take let the Drive go")
        let driveOpen = Mutex<[Bool]>([])
        recorder.reportWaitLimit = .seconds(300)
        recorder.reportWriter = { copy, allowed in
            if copy.folder.path.hasPrefix(drive.path) { driveOpen.withLock { $0.append(opened.count > ended.count) } }
            Recorder.writeReports(copy, allowed)
        }

        recorder.regenerateReports()
        await recorder.waitForRepair()

        #expect(driveOpen.withLock { $0 } == [true], "the Drive's extras were written without access to the Drive")
        #expect(opened.count == ended.count, "the rewrite let the Drive go")
    }

    enum Delete: String, CaseIterable, Sendable { case take, deviceCopy }

    @Test("A rewrite that read the Show before a delete doesn't put the deleted Take back in the report (#1325)", arguments: Delete.allCases)
    func deleteDuringRewrite(delete: Delete) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let device = root.appending(path: "Device"), drive = root.appending(path: "Drive")
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        let recorder = Recorder(
            deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay },
            destinationCheckInterval: nil)
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        try await take(recorder, audio, allowance(.pro))
        try await take(recorder, audio, allowance(.pro))
        let report = device.appending(path: "\(show)/Report.html")
        #expect(contents(report)?.contains("Take 01") == true)
        // The first rewrite has read the Show with Take 01, and writes that once the delete is done, or after 3 seconds: a
        // delete that waits for the rewrite isn't done before it.
        let deleted = TestGate(), calls = Mutex(0), hasRead = Mutex(false)
        defer { deleted.open() }
        recorder.reportWaitLimit = .seconds(300)
        recorder.reportWriter = { copy, allowed in
            guard calls.withLock({ $0 += 1; return $0 }) == 1 else { return Recorder.writeReports(copy, allowed) }
            let listed = try? Data(contentsOf: report)
            hasRead.withLock { $0 = true }
            deleted.wait(timeout: .seconds(3))
            try? listed?.write(to: report)
        }
        recorder.regenerateReports()
        try await waitUntil { hasRead.withLock { $0 } }
        try recorder.endShow()

        let outcome = switch delete {
        case .take: await recorder.deleteTakeOffMain(1, ofShow: show, from: [.device], allowsProExtras: true)
        case .deviceCopy: await recorder.deleteDeviceCopy(of: show, take: 1, allowsProExtras: true)
        }
        deleted.open()
        await recorder.waitForRepair()

        #expect(outcome.deleted == [.device], "\(outcome.failed)")
        let after = try #require(contents(report))
        #expect(after.contains("Take 02") && !after.contains("Take 01"), "the report lists the deleted Take")
    }
}

/// Delete from iPhone (#925) brings the Device's extras up to date the way every other change does: through the recorder's
/// one writer, off the main thread (#1325).
extension RecorderReleaseTests {
    @Test("Deleting the Device copy of a Take the Drive holds rewrites the Device's extras through the one writer, off the main thread (#1325)")
    func checkedDeviceCopyDeleteRewritesOffMain() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeKeptTake()
        try makeOrdinary()
        let recorder = self.recorder()
        let calls = Mutex<[(onMain: Bool, folder: URL, allowed: Bool)]>([])
        recorder.reportWriter = { copy, allowed in
            calls.withLock { $0.append((Thread.isMainThread, copy.folder, allowed)) }
            Recorder.writeReports(copy, allowed)
        }

        let outcome = await recorder.deleteDeviceCopy(of: "2026-10-06 Show", take: 1, allowsProExtras: false)

        #expect(outcome.deleted == [.device], "\(outcome.failed)")
        let seen = calls.withLock { $0 }
        #expect(seen.count == 1, "the Device's extras were brought up to date once, through the writer")
        #expect(seen.first?.onMain == false, "the extras were written on the main thread")
        #expect(seen.first?.folder.standardizedFileURL == device.appending(path: "2026-10-06 Show").standardizedFileURL)
        #expect(seen.first?.allowed == false)
    }
}
