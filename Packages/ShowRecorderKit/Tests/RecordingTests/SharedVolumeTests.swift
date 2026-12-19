import Foundation
@testable import Recording
import Testing

/// Copies on one volume (#992), with the volume each folder is on given by the test.
@Suite("Shared volume")
struct SharedVolumeTests {
    let device = URL(filePath: "/Device/Shows/Show/Take 01")
    let driveOnDevice = URL(filePath: "/Device/OnMyiPad/ShowRecorder/Show/Take 01")
    let stick = URL(filePath: "/Volumes/T7/Show/Take 01")

    /// The Device and a folder "On My iPad" are one volume; the stick another; anything else unknown.
    func volume(_ url: URL) -> VolumeID? {
        if url.path.hasPrefix("/Device") { return VolumeID("internal") }
        if url.path.hasPrefix("/Volumes/T7") { return VolumeID("T7") }
        return nil
    }

    @Test("Two Copies on one volume are two writers each")
    func sameVolume() {
        let writers = SharedVolume.writers([device, driveOnDevice], volume: volume)
        #expect(writers[device] == 2)
        #expect(writers[driveOnDevice] == 2)
    }

    @Test("A Drive on its own volume (an external drive) is one writer, as before")
    func externalDrive() {
        let writers = SharedVolume.writers([device, stick], volume: volume)
        #expect(writers[device] == 1)
        #expect(writers[stick] == 1)
    }

    @Test("A folder whose volume is unknown (a cloud folder, or the rule off) counts alone")
    func unknownVolume() {
        let cloud = URL(filePath: "/Cloud/Show/Take 01")
        #expect(SharedVolume.writers([device, cloud], volume: volume) == [device: 1, cloud: 1])
        #expect(SharedVolume.writers([device, driveOnDevice], volume: { _ in nil }) == [device: 1, driveOnDevice: 1])
    }

    @Test("A Drive joining counts the Copies already writing to its volume")
    func joining() {
        #expect(SharedVolume.writers(joining: driveOnDevice, alongside: [device], volume: volume) == 2)
        #expect(SharedVolume.writers(joining: stick, alongside: [device], volume: volume) == 1)
        #expect(SharedVolume.writers(joining: driveOnDevice, alongside: [], volume: volume) == 1)
        #expect(SharedVolume.writers(joining: driveOnDevice, alongside: [device], volume: { _ in nil }) == 1)
    }

    @Test("Same volume only when both are known and equal")
    func same() {
        #expect(SharedVolume.same(device, driveOnDevice, volume: volume))
        #expect(!SharedVolume.same(device, stick, volume: volume))
        #expect(!SharedVolume.same(device, URL(filePath: "/Cloud/x"), volume: volume))
        #expect(!SharedVolume.same(device, driveOnDevice, volume: { _ in nil }))
    }

    @Test("A real folder has a volume, the same as its sibling's")
    func readsTheSystem() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SharedVolumeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "a"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: "b"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let a = try #require(VolumeID.of(root.appending(path: "a")))
        #expect(VolumeID.of(root.appending(path: "b")) == a)
        // A folder not made yet is read at its nearest existing parent.
        #expect(VolumeID.of(root.appending(path: "a/Take 01")) == a)
    }
}
