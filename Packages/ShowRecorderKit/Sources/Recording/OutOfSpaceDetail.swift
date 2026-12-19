import Destinations
import Foundation

/// Both free-space figures for one volume, in bytes, as the system reports them (#992, GlitchTip SHOWRECORDER-3). Read
/// only for a report: which figure the space reserve checks use is left to `DriveFolderStore.availableBytes`.
public struct VolumeFreeSpace: Equatable, Sendable {
    /// `volumeAvailableCapacityForImportantUsageKey`: counts purgeable space the system may not free in time. Nil when the
    /// volume doesn't report it.
    public var importantBytes: Int64?
    /// `volumeAvailableCapacityKey`: the space free now. Nil when the volume doesn't report it.
    public var availableBytes: Int64?

    public init(importantBytes: Int64?, availableBytes: Int64?) {
        self.importantBytes = importantBytes
        self.availableBytes = availableBytes
    }

    /// Reads both figures on the volume holding `url`. A figure the volume doesn't report stays nil, never 0.
    public static func read(at url: URL) -> VolumeFreeSpace {
        #if canImport(Darwin)
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        return VolumeFreeSpace(
            importantBytes: values?.volumeAvailableCapacityForImportantUsage,
            availableBytes: values?.volumeAvailableCapacity.map(Int64.init))
        #else
        return VolumeFreeSpace(importantBytes: nil, availableBytes: nil)
        #endif
    }
}

/// What a write that ran out of space (NSCocoaErrorDomain 640, `NSFileWriteOutOfSpaceError`) adds to its crash report: which
/// Destination it was writing and the free space on that Destination's volume. Never a path or a folder name (ADR 0007).
public struct OutOfSpaceDetail: Equatable, Sendable {
    public var destination: DestinationKind
    public var free: VolumeFreeSpace

    public init(destination: DestinationKind, free: VolumeFreeSpace) {
        self.destination = destination
        self.free = free
    }

    /// Whether `error` is NSCocoaErrorDomain 640.
    public static func isOutOfSpace(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && error.code == CocoaError.fileWriteOutOfSpace.rawValue
    }

    /// The detail for `error`, met writing `destination` at `folder`; nil for any other error, and then nothing is read.
    static func make(
        for error: any Error, destination: DestinationKind, folder: URL, read: (URL) -> VolumeFreeSpace
    ) -> OutOfSpaceDetail? {
        guard isOutOfSpace(error) else { return nil }
        return OutOfSpaceDetail(destination: destination, free: read(folder))
    }

    /// The crash report's tags: the Destination kind and each figure the volume reported, in bytes. A figure it didn't
    /// report is left out rather than sent as 0, which would read as a full volume.
    public var tags: [String: String] {
        var tags = ["destination": destination.rawValue]
        if let important = free.importantBytes { tags["free_bytes_important"] = String(important) }
        if let available = free.availableBytes { tags["free_bytes_available"] = String(available) }
        return tags
    }
}
