@testable import Recording
import Testing

/// What Settings › Storage says about a Drive folder on the iPhone or iPad itself (#992).
@Suite("Shared volume note")
struct SharedVolumeNoteTests {
    @Test("It says plainly that the folder is on the device, and what a second Copy there is good for")
    func wording() {
        #expect(SharedVolumeNote.text(deviceWord: "iPad", bothCopies: true) == """
            This folder is on this iPad, not a separate drive. It guards against deleting a file by mistake, not against \
            losing the iPad. Both Copies use this iPad's free space, so the time left counts them together.
            """)
        #expect(SharedVolumeNote.text(deviceWord: "iPhone", bothCopies: false) == """
            This folder is on this iPhone, not a separate drive. It guards against deleting a file by mistake, not against \
            losing the iPhone.
            """)
    }

    @Test("Both Copies count against the Device's volume only when a Take pressed now writes both there")
    func copiesOnDeviceVolume() {
        func copies(shares: Bool = true, recordTo: RecordTo = .both, isOffered: Bool = true, driveAllowed: Bool = true, driveAvailable: Bool = true) -> Int {
            SharedVolumeNote.copiesOnDeviceVolume(
                sharesDeviceVolume: shares, recordTo: recordTo, isOffered: isOffered, driveAllowed: driveAllowed, driveAvailable: driveAvailable)
        }
        #expect(copies() == 2)
        // Record to not offered: every Take goes to both, whatever was saved.
        #expect(copies(recordTo: .device, isOffered: false) == 2)
        // An external drive or a cloud folder, or the rule off.
        #expect(copies(shares: false) == 1)
        // One Copy only: This iPhone, Drive only, Free, or no Drive there.
        #expect(copies(recordTo: .device) == 1)
        #expect(copies(recordTo: .drive) == 1)
        #expect(copies(driveAllowed: false) == 1)
        #expect(copies(driveAvailable: false) == 1)
    }
}
