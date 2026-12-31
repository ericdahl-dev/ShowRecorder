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

    // Where folders picked in the Files app live on an iPhone or iPad, and on a Mac.
    static let onMyIPad = "/private/var/mobile/Containers/Shared/AppGroup/0C7A3DB2-BA52-4B54-9F1E-E95027E673A9/File Provider Storage/Takes"
    static let onMyIPadInAnApp = "/private/var/mobile/Containers/Data/Application/AB12CD34-0000-4000-8000-000000000001/Documents/Takes"
    static let iCloudDrive = "/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Takes"
    static let thirdPartyProvider = "/private/var/mobile/Containers/Shared/AppGroup/9F3E1A22-7C4B-4D8E-A1B2-C3D4E5F60718/File Provider Storage/Dropbox/Takes"
    static let macCloudStorage = "/Users/eric/Library/CloudStorage/GoogleDrive-eric/My Drive/Takes"

    @Test("Local-only storage: On My iPhone or iPad (its own folder or an app's), or a Mac's own disk", arguments: [
        SharedVolumeTests.onMyIPad, SharedVolumeTests.onMyIPadInAnApp, "/var/mobile/Containers/Data/Application/AB12/Documents/Takes", "/Users/eric/Music/Takes",
    ])
    func localOnly(path: String) {
        #expect(LocalOnlyFolder.isLocalOnly(path: path, isUbiquitous: false))
        // A File Provider or iCloud Drive controls it: not local-only, wherever it is.
        #expect(!LocalOnlyFolder.isLocalOnly(path: path, isUbiquitous: true))
    }

    @Test("Not local-only: iCloud Drive, a third-party provider, a Mac's cloud storage, anything unknown", arguments: [
        (SharedVolumeTests.iCloudDrive, true), (SharedVolumeTests.iCloudDrive, false), (SharedVolumeTests.thirdPartyProvider, true),
        (SharedVolumeTests.macCloudStorage, false), (SharedVolumeTests.macCloudStorage, true),
        ("/Users/eric/Library/Mobile Documents/com~apple~CloudDocs/Takes", false),
        ("/private/var/mobile/Containers/Shared/AppGroup/0C7A3DB2/Library/Caches", false), ("/Volumes/T7/Takes", false), ("/tmp/Takes", false),
    ])
    func notLocalOnly(path: String, isUbiquitous: Bool) {
        #expect(!LocalOnlyFolder.isLocalOnly(path: path, isUbiquitous: isUbiquitous))
    }

    @Test("An unreadable sync flag on the picked folder itself is not local-only (#1397)")
    func unreadableOwnFlag() {
        let folder = URL(filePath: Self.thirdPartyProvider)
        let ubiquitous = LocalOnlyFolder.isUbiquitous(folder, read: { _ in throw CocoaError(.fileReadUnknown) })
        #expect(!LocalOnlyFolder.isLocalOnly(path: folder.path, isUbiquitous: ubiquitous))
    }

    @Test("An unreadable sync flag on a parent folder still counts as not synced (#1397)")
    func unreadableParentFlag() {
        let folder = URL(filePath: Self.thirdPartyProvider)
        let ubiquitous = LocalOnlyFolder.isUbiquitous(folder, read: { url in
            if url.standardizedFileURL.path == folder.standardizedFileURL.path { return false }
            throw CocoaError(.fileReadUnknown)
        })
        #expect(LocalOnlyFolder.isLocalOnly(path: folder.path, isUbiquitous: ubiquitous))
    }

    @Test("An iCloud Drive or third-party provider folder on the Device's own volume behaves as today: it counts alone (#992)")
    func cloudFolderOnDeviceVolume() {
        let device = URL(filePath: "/private/var/mobile/Containers/Data/Application/AB12/Documents/Shows")
        let ubiquitous: Set<String> = [Self.iCloudDrive, Self.thirdPartyProvider]
        // Every folder here reads the Device's own volume identifier, as cloud folders on an iPhone do.
        let reading: (URL) -> VolumeID? = { url in
            VolumeID.ofLocalOnly(
                url, isLocalOnly: { LocalOnlyFolder.isLocalOnly(path: $0.path, isUbiquitous: ubiquitous.contains($0.path)) },
                volume: { _ in VolumeID("data") })
        }
        for cloud in [Self.iCloudDrive, Self.thirdPartyProvider].map({ URL(filePath: $0) }) {
            #expect(!SharedVolume.same(device, cloud, volume: reading), "no note in Settings")
            #expect(SharedVolume.writers([device, cloud], volume: reading) == [device: 1, cloud: 1])
            #expect(SharedVolume.writers(joining: cloud, alongside: [device], volume: reading) == 1)
        }
        let local = URL(filePath: Self.onMyIPad)
        #expect(SharedVolume.same(device, local, volume: reading))
        #expect(SharedVolume.writers([device, local], volume: reading) == [device: 2, local: 2])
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
