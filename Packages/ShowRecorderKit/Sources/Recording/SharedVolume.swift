import Foundation

/// Which volume a folder is on (#992). A Drive folder picked under "On My iPad" is on the Device's own storage, so both
/// Copies of a Take drain that one volume, at twice the rate of either alone.
public struct VolumeID: Hashable, @unchecked Sendable {
    /// The system's identifier for the volume, compared as it says (`isEqual`). Never changed once read.
    private let value: AnyHashable

    /// A volume named by `value`; tests use a string.
    public init(_ value: some Hashable & Sendable) { self.value = AnyHashable(value) }

    private init(object: NSObject) { value = AnyHashable(object) }

    /// The volume holding `url`, read at its nearest existing folder (a Take folder may not exist yet), inside the folder's
    /// security scope, as a Drive folder from the Files picker needs. Nil when the system can't say. A busy USB stick can
    /// take hundreds of milliseconds to answer, so not on the main actor during a Take.
    public static func of(_ url: URL) -> VolumeID? {
        var url = url
        while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 {
            url = url.deletingLastPathComponent()
        }
        #if canImport(Darwin)
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        #endif
        guard let identifier = try? url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject else { return nil }
        return VolumeID(object: identifier)
    }
}

/// Destinations that share a volume (#992): each Copy written to it uses its free space, so they count against it together.
/// A folder whose volume is unknown (or with `SharedVolumeAvailability` off, every folder) counts alone, as before.
public enum SharedVolume {
    /// For each of `folders`, how many of them are on its volume, itself included.
    static func writers(_ folders: [URL], volume: (URL) -> VolumeID?) -> [URL: Int] {
        let volumes = folders.map { ($0, volume($0)) }
        var counts: [VolumeID: Int] = [:]
        for case (_, let id?) in volumes { counts[id, default: 0] += 1 }
        return Dictionary(volumes.map { folder, id in (folder, id.flatMap { counts[$0] } ?? 1) }, uniquingKeysWith: { first, _ in first })
    }

    /// How many Copies write to `folder`'s volume once it joins: its own and those of `others` known to be on that volume.
    static func writers(joining folder: URL, alongside others: [URL], volume: (URL) -> VolumeID?) -> Int {
        guard let id = volume(folder) else { return 1 }
        return 1 + others.filter { volume($0) == id }.count
    }

    /// Whether `a` and `b` are known to be on one volume.
    public static func same(_ a: URL, _ b: URL, volume: (URL) -> VolumeID?) -> Bool {
        guard let id = volume(a) else { return false }
        return volume(b) == id
    }
}
