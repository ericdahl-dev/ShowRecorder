import Destinations
import Foundation

/// One event being recorded. Holds one or more Takes, each in its own folder, with a Copy on the
/// Device and, when a Drive folder is available, a Copy on the Drive under the same name.
public struct Show: Sendable, Equatable {
    public let name: String
    /// The Show folder on the Device.
    public let folder: URL
    /// The Show folder on the Drive, when the current Take is also written there.
    public private(set) var driveFolder: URL?
    public private(set) var takeCount: Int
    /// When the Show started. Written to `Show.json` in every Copy.
    public let startedAt: Date
    /// When the Show was ended, or nil while it is open.
    public private(set) var endedAt: Date?
    /// Where the Show is, as the operator typed it. Nil when none was given.
    public let venue: String?
    /// When the last Take in the Show ended, or nil while it has none. A Show with no Take for `idleLimit`
    /// ends, counting from here (or from `startedAt` when there is no Take).
    public private(set) var lastTakeEndedAt: Date?
    /// The names the operator typed for USB Channels (from 1), kept so the Show's later Takes start with them.
    public private(set) var channelNames: [Int: String] = [:]
    /// Whether a Drive Copy of this Show was ever created. Written to `Show.json`, so the Show list can tell
    /// "Drive not connected now" from "never written" later.
    public private(set) var driveCopyWritten = false
    /// Gain changes made on the Mixer between this Show's Takes (#450).
    public private(set) var gainChanges: [TakeMetadata.GainChange] = []

    /// Fields of `Show.json` from a newer ShowRecorder, kept from a resumed Show's file to every save of it.
    var newerFields: UnknownFields?

    /// How long a Show can go with no Take before the next record starts a new one.
    static let idleLimit: TimeInterval = 6 * 3600

    init(name: String, folder: URL, driveFolder: URL? = nil, takeCount: Int, startedAt: Date = .distantPast, endedAt: Date? = nil, venue: String? = nil, lastTakeEndedAt: Date? = nil, channelNames: [Int: String] = [:], driveCopyWritten: Bool = false, gainChanges: [TakeMetadata.GainChange] = []) {
        self.gainChanges = gainChanges
        self.driveCopyWritten = driveCopyWritten
        self.channelNames = channelNames
        self.venue = venue
        self.lastTakeEndedAt = lastTakeEndedAt
        self.name = name
        self.folder = folder
        self.driveFolder = driveFolder
        self.takeCount = takeCount
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    /// Every Copy of the Show folder, by Destination.
    public var copies: [DestinationKind: Show] {
        var copies: [DestinationKind: Show] = [.device: Show(name: name, folder: folder, takeCount: takeCount, startedAt: startedAt, endedAt: endedAt)]
        copies[.drive] = driveFolder.map { Show(name: name, folder: $0, takeCount: takeCount, startedAt: startedAt, endedAt: endedAt) }
        return copies
    }

    /// Creates the Show folder on the Device (and on the Drive, if given), named "YYYY-MM-DD Show"
    /// from the start date. If that name is taken on either, a number is added ("… Show 2").
    static func create(in deviceParent: URL, drive driveParent: URL?, on date: Date, name given: String? = nil, venue: String? = nil) throws -> Show {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let trimmed = Self.folderSafe(given ?? "")
        let base = String(format: "%04d-%02d-%02d ", c.year ?? 0, c.month ?? 0, c.day ?? 0) + (trimmed.isEmpty ? "Show" : trimmed)
        let fm = FileManager.default
        let parents = [deviceParent] + (driveParent.map { [$0] } ?? [])
        for parent in parents { try fm.createDirectory(at: parent, withIntermediateDirectories: true) }
        var name = base
        var suffix = 2
        while parents.contains(where: { fm.fileExists(atPath: $0.appending(path: name).path) }) {
            name = "\(base) \(suffix)"
            suffix += 1
        }
        let folder = deviceParent.appending(path: name, directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let venue = venue?.trimmingCharacters(in: .whitespacesAndNewlines)
        var show = Show(name: name, folder: folder, takeCount: 0, startedAt: date, venue: venue?.isEmpty == false ? venue : nil)
        try show.file.write(to: folder)
        try show.useDrive(driveParent)
        return show
    }

    /// A name the operator typed, made usable as a folder name: trimmed, "/" and ":" turned into "-", and
    /// leading dots dropped so the folder isn't hidden. It is never refused.
    static func folderSafe(_ name: String) -> String {
        var safe = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        while safe.hasPrefix(".") { safe.removeFirst() }
        return NameLimit.cut(safe.trimmingCharacters(in: .whitespacesAndNewlines)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Writes this Show's next Takes to the Drive folder `parent` as well (creating the Show folder
    /// there under the same name), or to the Device only when `parent` is nil.
    /// `writingDevice` false leaves the Device's `Show.json` alone: a job that runs off the main actor holds only a copy of
    /// the Show, and writing that copy later could undo what the Show has written since (#914).
    mutating func useDrive(_ parent: URL?, writingDevice: Bool = true) throws {
        guard let parent else {
            driveFolder = nil
            return
        }
        let folder = parent.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        driveFolder = folder
        driveCopyWritten = true
        try file.write(to: folder)
        if writingDevice { try? file.write(to: self.folder) }
    }

    /// What `Show.json` holds for this Show.
    var file: ShowFile {
        ShowFile(
            name: name, startedAt: startedAt, endedAt: endedAt, venue: venue, lastTakeEndedAt: lastTakeEndedAt,
            channelNames: channelNames.isEmpty ? nil : Dictionary(uniqueKeysWithValues: channelNames.map { (String($0.key), $0.value) }),
            driveCopyWritten: driveCopyWritten ? true : nil,
            gainChanges: gainChanges.isEmpty ? nil : gainChanges, takes: takeCount > 0 ? takeCount : nil, unknownFields: newerFields)
    }

    /// Logs a gain change made between Takes, in every Copy's `Show.json` but `skipped`.
    mutating func logGainChange(_ change: TakeMetadata.GainChange, skipping skipped: Set<DestinationKind> = []) {
        gainChanges.append(change)
        for kind in DestinationKind.allCases where !skipped.contains(kind) { if let copy = copies[kind] { try? file.write(to: copy.folder) } }
    }

    /// Adopts `names` for later Takes without rewriting the files (the Device's was written when the names were typed; the Drive's is written at Stop).
    mutating func keepChannelNames(_ names: [Int: String]) { channelNames = names }

    /// Keeps the typed channel names in `Show.json` in every Copy but `skipped`. A Copy that can't be written is skipped.
    mutating func setChannelNames(_ names: [Int: String], skipping skipped: Set<DestinationKind> = []) {
        channelNames = names
        for kind in DestinationKind.allCases where !skipped.contains(kind) { if let copy = copies[kind] { try? file.write(to: copy.folder) } }
    }

    /// Whether the Show has had no Take for the idle limit as of `date`.
    func isIdle(at date: Date) -> Bool {
        date.timeIntervalSince(lastTakeEndedAt ?? startedAt) >= Self.idleLimit
    }

    /// Records when a Take ended, in every Copy but `skipped`, for the idle rule.
    mutating func noteTakeEnded(at date: Date, skipping skipped: Set<DestinationKind> = []) {
        lastTakeEndedAt = date
        for kind in DestinationKind.allCases where !skipped.contains(kind) { if let copy = copies[kind] { try? file.write(to: copy.folder) } }
    }

    /// Marks the Show ended in every Copy it has. A Copy that can't be written is skipped: the Show ends anyway.
    mutating func end(at date: Date, skipping skipped: Set<DestinationKind> = []) {
        endedAt = date
        for kind in DestinationKind.allCases where !skipped.contains(kind) { if let copy = copies[kind] { try? file.write(to: copy.folder) } }
    }

    /// The Show that was left open: the one in `deviceParent` with a readable `Show.json` that isn't ended,
    /// newest start first. Any other open Show is marked ended (one Show is open at a time). Folders without
    /// a readable `Show.json`, such as Shows from before it existed, are left alone and never picked.
    static func findOpen(in deviceParent: URL) -> Show? {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: deviceParent.path) else { return nil }
        var open: [(folder: URL, file: ShowFile)] = []
        for name in names {
            let folder = deviceParent.appending(path: name, directoryHint: .isDirectory)
            guard let file = ShowFile.read(from: folder), file.endedAt == nil else { continue }
            open.append((folder, file))
        }
        open.sort { $0.file.startedAt > $1.file.startedAt }
        guard let newest = open.first else { return nil }
        for older in open.dropFirst() {
            var ended = older.file
            ended.endedAt = newest.file.startedAt
            try? ended.write(to: older.folder)
        }
        let takes = ((try? fm.contentsOfDirectory(atPath: newest.folder.path)) ?? [])
            .compactMap { $0.hasPrefix("Take ") ? Int($0.dropFirst(5)) : nil }
        var show = Show(name: newest.file.name, folder: newest.folder, takeCount: max(takes.max() ?? 0, newest.file.takes ?? 0), startedAt: newest.file.startedAt,
                    venue: newest.file.venue, lastTakeEndedAt: newest.file.lastTakeEndedAt,
                    channelNames: newest.file.channelNames?.reduce(into: [:]) { if let number = Int($1.key) { $0[number] = $1.value } } ?? [:],
                    driveCopyWritten: newest.file.driveCopyWritten ?? false, gainChanges: newest.file.gainChanges ?? [])
        show.newerFields = newest.file.unknownFields
        return show
    }

    /// The Show that started most recently before `show`, in `deviceParent`, read from its `Show.json`.
    static func lastShow(before show: Show, in deviceParent: URL) -> (name: String, channelNames: [Int: String])? {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: deviceParent.path)) ?? []
        let earlier = names.compactMap { name -> (name: String, file: ShowFile)? in
            guard name != show.name, let file = ShowFile.read(from: deviceParent.appending(path: name, directoryHint: .isDirectory)),
                  file.startedAt <= show.startedAt else { return nil }
            return (name, file)
        }
        guard let last = earlier.max(by: { $0.file.startedAt < $1.file.startedAt }) else { return nil }
        let names2 = last.file.channelNames?.reduce(into: [Int: String]()) { if let n = Int($1.key) { $0[n] = $1.value } } ?? [:]
        return (last.name, names2)
    }

    /// Takes over the Drive folder another copy of this Show got by `useDrive`, which was called off the session (#814).
    mutating func adoptDrive(from other: Show) {
        driveFolder = other.driveFolder
        driveCopyWritten = other.driveCopyWritten
    }

    /// Starts writing the running Take to the Drive folder `parent` too: the Show folder there (under
    /// the same name) and a folder for the current Take. Returns that Take folder.
    mutating func joinDrive(_ parent: URL, writingDevice: Bool = true) throws -> URL {
        try useDrive(parent, writingDevice: writingDevice)
        let takeFolder = driveFolder!.appending(path: TakeMetadata.name(take: takeCount), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: takeFolder, withIntermediateDirectories: false)
        return takeFolder
    }

    /// Gives back the Take number a start that came to nothing used (#914), in `Show.json` too.
    mutating func giveBackTake() {
        guard takeCount > 0 else { return }
        takeCount -= 1
        try? file.write(to: folder)
    }

    /// Creates "Take NN" for the next Take in every Copy, the Device's first, and returns the folders by Copy.
    mutating func createNextTakeFolder() throws -> [DestinationKind: URL] {
        takeCount += 1
        let takeName = TakeMetadata.name(take: takeCount)
        var folders: [DestinationKind: URL] = [:]
        for (kind, showFolder) in [(DestinationKind.device, folder)] + (driveFolder.map { [(.drive, $0)] } ?? []) {
            let takeFolder = showFolder.appending(path: takeName, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: takeFolder, withIntermediateDirectories: false)
            folders[kind] = takeFolder
        }
        // The number is kept in Show.json, so it survives a relaunch even when the Device keeps no folder for it.
        try? file.write(to: folder)
        return folders
    }
}
