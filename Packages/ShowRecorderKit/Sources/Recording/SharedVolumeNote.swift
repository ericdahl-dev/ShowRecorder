/// What Settings › Storage says when the Drive folder is on the iPhone, iPad or Mac itself (#992, `SharedVolumeAvailability`),
/// and how many Copies its time left counts against that one volume.
public enum SharedVolumeNote {
    /// `deviceWord` is "iPhone", "iPad" or "Mac". `bothCopies`: a Take pressed now writes both Copies there, so the last
    /// sentence says why the time left is shorter.
    public static func text(deviceWord: String, bothCopies: Bool) -> String {
        let note = "This folder is on this \(deviceWord), not a separate drive. It guards against deleting a file by mistake, not against losing the \(deviceWord)."
        return bothCopies ? note + " Both Copies use this \(deviceWord)'s free space, so the time left counts them together." : note
    }

    /// Copies a Take pressed now writes to the Device's volume: two when the Drive folder is on it and the Take goes to both
    /// (where Record to isn't offered, every Take does), otherwise one.
    public static func copiesOnDeviceVolume(
        sharesDeviceVolume: Bool, recordTo: RecordTo, isOffered: Bool, driveAllowed: Bool, driveAvailable: Bool
    ) -> Int {
        sharesDeviceVolume && driveAvailable && recordTo.atPress(isOffered: isOffered, driveAllowed: driveAllowed) == .both ? 2 : 1
    }
}
