import AudioIO
import Destinations
import Foundation
import Testing

@testable import Recording

/// Deleting one channel's file from a Take, in the Copies chosen. Permanent.
@MainActor
@Suite("Delete a channel's file")
struct StemDeleterTests {
    let root: URL
    var device: URL { root.appending(path: "Device") }
    var drive: URL { root.appending(path: "Drive") }
    let show = "2026-10-06 Show"

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "StemDeleterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "Drive"), withIntermediateDirectories: true)
    }

    /// One Take of 3 channels in an ended Show, in both Copies.
    func record() async throws -> Recorder {
        let drive = drive
        let recorder = Recorder(deviceFolder: device, driveFolder: { DriveAccess(folder: drive) }, now: { RecordingTakeTests.showDay })
        let audio = FakeAudioDevice(inputChannelCount: 3)
        try recorder.getReady(audio)
        try recorder.startTake()
        audio.deliver([[0.1], [0.1], [0.1]])
        try await recorder.stopTake()
        recorder.standDown()
        try recorder.endShow()
        return recorder
    }

    func exists(_ parent: URL, _ path: String) -> Bool { FileManager.default.fileExists(atPath: parent.appending(path: path).path) }

    func channels(_ parent: URL) throws -> [Int] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(TakeMetadata.self, from: Data(contentsOf: parent.appending(path: "\(show)/Take 01/Take.json"))).usbChannels.map(\.usbChannel)
    }

    @Test("Deleting channel 2 removes its file and its Take.json entry in both Copies, leaves channels 1 and 3, and drops it from the report and Reaper project")
    func channelGoes() async throws {
        _ = try await record()

        let outcome = StemDeleter.delete(channel: 2, inTake: 1, ofShow: show, from: [.device, .drive], device: device, drive: drive, openShow: nil, allowsProExtras: true)

        #expect(outcome.deleted == [.device, .drive])
        for parent in [device, drive] {
            #expect(!exists(parent, "\(show)/Take 01/02 USB 02.wav"))
            #expect(exists(parent, "\(show)/Take 01/01 USB 01.wav") && exists(parent, "\(show)/Take 01/03 USB 03.wav"))
            #expect(try channels(parent) == [1, 3])
            let project = try String(contentsOf: parent.appending(path: "\(show)/\(show).rpp"), encoding: .utf8)
            #expect(!project.contains("02 USB 02.wav") && project.contains("03 USB 03.wav"))
        }
    }

    @Test("Device only keeps the channel on the Drive; a later Marker rename and channel rename still work on the Copy that lacks it")
    func oneCopyThenRename() async throws {
        let recorder = try await record()
        _ = StemDeleter.delete(channel: 2, inTake: 1, ofShow: show, from: [.device], device: device, drive: drive, openShow: nil, allowsProExtras: true)
        #expect(try channels(device) == [1, 3] && channels(drive) == [1, 2, 3])
        #expect(exists(drive, "\(show)/Take 01/02 USB 02.wav"))

        let copies: [DestinationKind: URL] = [.device: device.appending(path: "\(show)/Take 01"), .drive: drive.appending(path: "\(show)/Take 01")]
        let named = ChannelRenamer.rename(names: [2: "Bass", 3: "Keys"], in: copies, allowsProExtras: true)
        #expect(named.renamed == [.device, .drive] && named.failed.isEmpty)
        #expect(exists(device, "\(show)/Take 01/03 Keys.wav") && !exists(device, "\(show)/Take 01/02 Bass.wav"))
        #expect(exists(drive, "\(show)/Take 01/02 Bass.wav"))
        _ = recorder
    }

    @Test("Refused: open Show, a channel that isn't there, an unsafe name or Take; a Drive that isn't there is reported")
    func refusals() async throws {
        _ = try await record()
        for (channel, take, name, open) in [(2, 1, show, show), (9, 1, show, nil), (0, 1, show, nil), (2, 5, show, nil), (2, 1, "../Drive", nil)] as [(Int, Int, String, String?)] {
            let outcome = StemDeleter.delete(channel: channel, inTake: take, ofShow: name, from: [.device, .drive], device: device, drive: drive, openShow: open, allowsProExtras: true)
            #expect(outcome.deleted.isEmpty, "\(name) take \(take) channel \(channel)")
        }
        #expect(try channels(device) == [1, 2, 3] && channels(drive) == [1, 2, 3])

        let noDrive = StemDeleter.delete(channel: 3, inTake: 1, ofShow: show, from: [.device, .drive], device: device, drive: nil, openShow: nil, allowsProExtras: true)
        #expect(noDrive.deleted == [.device] && noDrive.failed.map(\.copy) == [.drive])
        #expect(try channels(drive) == [1, 2, 3])
    }

    @Test("A stand-in folder that is a link is never followed: the delete is refused and what it points at is untouched (#627)")
    func standInLinkNotFollowed() async throws {
        _ = try await record()
        let takeFolder = device.appending(path: "\(show)/Take 01")
        var take = try TakeMetadata.read(fromTakeFolder: takeFolder)
        let standIn = TakeMetadata.StandIn(start: 0, end: 1)
        take.standIns = [standIn]
        try take.write(to: takeFolder)
        let outside = root.appending(path: "Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let file = take.usbChannels[0].stemFile
        try Data("keep".utf8).write(to: outside.appending(path: file))
        try FileManager.default.createSymbolicLink(at: takeFolder.appending(path: standIn.folderName), withDestinationURL: outside)

        let outcome = StemDeleter.delete(channel: 1, inTake: 1, ofShow: show, from: [.device], device: device, drive: drive, openShow: nil, allowsProExtras: true)

        #expect(outcome.deleted.isEmpty)
        #expect(FileManager.default.fileExists(atPath: outside.appending(path: file).path), "the target is untouched")
        #expect(try channels(device) == [1, 2, 3])
    }

    @Test("An empty list of stand-ins is no stand-in: the Stem at the top of the Take folder goes (#627)")
    func emptyStandInsIsNone() async throws {
        _ = try await record()
        let takeFolder = device.appending(path: "\(show)/Take 01")
        var take = try TakeMetadata.read(fromTakeFolder: takeFolder)
        take.standIns = []
        try take.write(to: takeFolder)
        let file = take.usbChannels[0].stemFile

        #expect(StemDeleter.delete(channel: 1, inTake: 1, ofShow: show, from: [.device], device: device, drive: drive, openShow: nil, allowsProExtras: true).deleted == [.device])
        #expect(!exists(device, "\(show)/Take 01/\(file)"))
    }

    @Test("The recorder refuses during a Take and for the open Show")
    func recorderDelete() async throws {
        let recorder = try await record()
        let audio = FakeAudioDevice(inputChannelCount: 3)
        try recorder.getReady(audio)
        try recorder.startTake()
        #expect(recorder.deleteChannel(2, inTake: 1, ofShow: show, from: [.device], allowsProExtras: true).deleted.isEmpty, "during a Take")
        try await recorder.stopTake()
        let open = try #require(recorder.currentShow?.name)
        #expect(recorder.deleteChannel(1, inTake: 1, ofShow: open, from: [.device], allowsProExtras: true).deleted.isEmpty, "the open Show")
        #expect(recorder.deleteChannel(2, inTake: 1, ofShow: show, from: [.device, .drive], allowsProExtras: true).deleted == [.device, .drive])
    }
}
