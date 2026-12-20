import AudioIO
import Foundation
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

        #expect(contents(report) != nil)
        #expect(contents(project) != nil)
    }
}
