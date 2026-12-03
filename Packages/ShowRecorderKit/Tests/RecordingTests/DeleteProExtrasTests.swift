import AudioIO
import Destinations
import Foundation
@testable import Recording
import Testing

/// Deleting a Take or a Stem follows the rule for a Show's extras (#438): the Show report and the Reaper project are
/// rewritten when the License allows them, or when they are already there. A delete never adds them to a Free Show (#1325).
@MainActor
@Suite("Deleting and the Pro extras")
struct DeleteProExtrasTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "DeleteProExtrasTests-\(UUID().uuidString)")
    let show = "2026-10-06 Show"
    let free = TakeAllowance(recordedChannels: [1, 2], showReport: false, reaperExport: false, namingByHand: false)
    let pro = TakeAllowance(recordedChannels: [1, 2], showReport: true, reaperExport: true, namingByHand: true)

    /// Three Takes of 2 channels in an ended Show, on the Device.
    func threeTakes(_ allowance: TakeAllowance) async throws -> Recorder {
        let recorder = Recorder(deviceFolder: root, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 2)
        try recorder.getReady(audio)
        for _ in 1...3 {
            try recorder.startTake(allowance: allowance)
            audio.deliver([[0.1], [0.1]])
            try await recorder.stopTake()
            await recorder.waitForRepair()
        }
        recorder.standDown()
        try recorder.endShow()
        return recorder
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: path).path) }
    var hasReport: Bool { exists("\(show)/Report.html") }
    var hasProject: Bool { exists("\(show)/\(show).RPP") }
    func read(_ path: String) throws -> String { try String(contentsOf: root.appending(path: path), encoding: .utf8) }

    @Test("On Free, deleting a Take and then a Stem adds no Show report and no Reaper project to a Show that has none (#1325)")
    func freeDeleteAddsNoExtras() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try await threeTakes(free)
        #expect(!hasReport && !hasProject, "a Free Take writes neither")

        let take = TakeDeleter.delete(take: 1, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: false)
        #expect(take.deleted == [.device])
        #expect(!hasReport, "deleting a Take wrote a Show report")
        #expect(!hasProject, "deleting a Take wrote a Reaper project")

        let stem = StemDeleter.delete(channel: 2, inTake: 2, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: false)
        #expect(stem.deleted == [.device])
        #expect(!hasReport, "deleting a Stem wrote a Show report")
        #expect(!hasProject, "deleting a Stem wrote a Reaper project")
    }

    @Test("On Free, the recorder's Take, Stem and Device copy deletes add no Show report and no Reaper project (#1325)")
    func freeRecorderDeletesAddNoExtras() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = try await threeTakes(free)

        #expect(await recorder.deleteTakeOffMain(1, ofShow: show, from: [.device], allowsProExtras: false).deleted == [.device])
        #expect(!hasReport && !hasProject, "deleting a Take")
        #expect(await recorder.deleteChannelOffMain(2, inTake: 2, ofShow: show, from: [.device], allowsProExtras: false).deleted == [.device])
        #expect(!hasReport && !hasProject, "deleting a Stem")
        // No Drive holds Take 3, so the Device's is its only copy.
        #expect(await recorder.deleteDeviceCopy(of: show, take: 3, allowsProExtras: false).deleted == [.device])
        #expect(!hasReport && !hasProject, "deleting a Take's Device copy")
    }

    @Test("On Pro, a delete writes the Show report and the Reaper project, even to a Show that had none")
    func proDeleteWritesExtras() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try await threeTakes(free)

        _ = TakeDeleter.delete(take: 1, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: true)
        #expect(hasReport && hasProject)
        #expect(try !read("\(show)/Report.html").contains("Take 01") && read("\(show)/Report.html").contains("Take 02"))

        _ = StemDeleter.delete(channel: 2, inTake: 2, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: true)
        #expect(try !read("\(show)/\(show).RPP").contains("Take 02/02 USB 02.wav"))
    }

    @Test("On Free, a Show report and a Reaper project that are already there are rewritten after a delete, so they never list what is gone")
    func extrasAlreadyThereAreRewritten() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try await threeTakes(pro)
        #expect(try read("\(show)/Report.html").contains("Take 02"))

        _ = TakeDeleter.delete(take: 2, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: false)
        #expect(try !read("\(show)/Report.html").contains("Take 02"))
        #expect(try !read("\(show)/\(show).RPP").contains("Take 02/"))

        _ = StemDeleter.delete(channel: 2, inTake: 3, ofShow: show, from: [.device], device: root, drive: nil, openShow: nil, allowsProExtras: false)
        #expect(try !read("\(show)/\(show).RPP").contains("Take 03/02 USB 02.wav"))
        #expect(try read("\(show)/\(show).RPP").contains("Take 03/01 USB 01.wav"))
    }
}

/// The Device copy of a Take the Drive also holds goes through the Drive check (#925), and follows the same rule (#1325).
extension RecorderReleaseTests {
    @Test("On Free, deleting the Device copy of a Take the Drive holds adds no Show report and no Reaper project (#1325)")
    func checkedDeviceCopyDeleteAddsNoExtras() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeKeptTake()
        try makeOrdinary()
        let showFolder = device.appending(path: "2026-10-06 Show")

        let outcome = await recorder().deleteDeviceCopy(of: "2026-10-06 Show", take: 1, allowsProExtras: false)

        #expect(outcome.deleted == [.device], "\(outcome.failed)")
        #expect(!FileManager.default.fileExists(atPath: showFolder.appending(path: "Report.html").path))
        #expect(!FileManager.default.fileExists(atPath: showFolder.appending(path: "2026-10-06 Show.RPP").path))
    }
}
