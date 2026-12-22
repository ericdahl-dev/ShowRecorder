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

extension VolumeID {
    /// The volume of `url` when it is local-only storage (`LocalOnlyFolder`), else nil, so it counts alone. A cloud folder's
    /// local copies are on the Device's own volume too, but they are synced elsewhere: a second Copy there is not like one
    /// "On My iPad", and its space is the provider's to manage. The rule's volume reader for every space check (#992).
    public static func ofLocalOnly(
        _ url: URL, isLocalOnly: (URL) -> Bool = LocalOnlyFolder.check, volume: (URL) -> VolumeID? = VolumeID.of
    ) -> VolumeID? {
        isLocalOnly(url) ? volume(url) : nil
    }
}

/// Whether a folder is storage that lives only on this hardware (#992): "On My iPhone" or "On My iPad", one of its app
/// folders, or a Mac's own disk. iCloud Drive and File Provider folders (Google Drive, Dropbox and the like) are not, nor is
/// anything this doesn't recognize: those count alone, as before.
///
/// Two signals, both needed:
/// - `isUbiquitousItemKey` false on the folder and every folder above it. Apple DTS: it means the item is under the control
///   of iCloud Drive or a File Provider (developer forums thread 781427).
/// - A path known to be local-only: an app's data container (`/Containers/Data/Application/`, "On My iPad" › an app), the
///   "On My iPad" root (`/Containers/Shared/AppGroup/<UUID>/File Provider Storage/`, the LocalStorage provider's group,
///   developer forums thread 700624), or a Mac's home folder. iCloud Drive's `Library/Mobile Documents` and a Mac's
///   `Library/CloudStorage` never are, whatever the key says. A third-party provider that is not replicated keeps its files
///   in its own app group's `File Provider Storage` too, so there the key is what tells them apart.
public enum LocalOnlyFolder {
    /// Reads `isUbiquitousItemKey` on `url` and the folders above it, inside the folder's security scope.
    public static func check(_ url: URL) -> Bool {
        isLocalOnly(path: url.standardizedFileURL.path, isUbiquitous: isUbiquitous(url))
    }

    static func isLocalOnly(path: String, isUbiquitous: Bool) -> Bool {
        guard !isUbiquitous else { return false }
        if path.contains("/Library/Mobile Documents/") || path.contains("/Library/CloudStorage/") { return false }
        if path.contains("/Containers/Data/Application/") { return true }
        let components = path.split(separator: "/", omittingEmptySubsequences: true)
        if let group = components.firstIndex(of: "AppGroup"), group > 0, components[group - 1] == "Shared",
           components.count > group + 2, components[group + 2] == "File Provider Storage" {
            return true
        }
        return path.hasPrefix("/Users/")
    }

    /// Whether iCloud Drive or a File Provider controls `url` or a folder above it. A value that can't be read counts as no, except on `url` itself.
    static func isUbiquitous(
        _ url: URL, read: (URL) throws -> Bool = { try $0.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem == true }
    ) -> Bool {
        #if canImport(Darwin)
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        #endif
        var folder = url.standardizedFileURL
        // The picked folder's own flag unreadable: not known to be local-only, so it counts alone as today (#1397).
        if (try? read(folder)) == nil { return true }
        while true {
            if (try? read(folder)) == true { return true }
            let parent = folder.deletingLastPathComponent()
            if parent.path == folder.path || parent.pathComponents.count <= 1 { return false }
            folder = parent
        }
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
