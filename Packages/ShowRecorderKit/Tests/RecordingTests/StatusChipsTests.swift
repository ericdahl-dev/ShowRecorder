import Destinations
import Foundation
import MixerLink
@testable import Recording
import Testing

@Suite("Status chips")
struct StatusChipsTests {
    /// One hour of 18 channels at 48 kHz, 24-bit.
    static let anHour: Int64 = 18 * 48_000 * 3 * 3_600

    func chips(
        deviceBytes: Int64 = StatusChipsTests.anHour,
        drive: DriveStatus = .notChosen,
        mixer: MixerLinkState = .notLinked,
        copies: TakeCopies = .none
    ) -> [StatusChip.Kind: StatusChip] {
        Dictionary(uniqueKeysWithValues: StatusChip.make(
            usbChannelCount: 18, deviceAvailableBytes: deviceBytes, drive: drive, mixer: mixer, copies: copies
        ).map { ($0.kind, $0) })
    }

    func drive(bytes: Int64) -> DriveStatus {
        .available(Drive(folder: URL(filePath: "/Volumes/SSD"), name: "SSD", availableBytes: bytes))
    }

    @Test("Time left follows the Ready input's sample rate: the same space lasts longer at 44.1 kHz, half as long at 96 kHz (#298)")
    func timeLeftAtInputRate() {
        func texts(_ rate: Int) -> [String] {
            StatusChip.make(
                usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour), mixer: .notLinked,
                copies: .none, sampleRate: rate
            ).filter { $0.kind != .mixer }.map(\.text)
        }
        #expect(texts(48_000) == ["Device 1 h 00 min", "Drive 1 h 00 min"])
        #expect(texts(44_100) == ["Device 1 h 05 min", "Drive 1 h 05 min"])
        #expect(texts(96_000) == ["Device 30 min", "Drive 30 min"])
    }

    @Test("A Drive folder on the Device's own volume (#992): both chips count the two Copies against its free space", arguments: [44_100, 48_000, 88_200, 96_000])
    func sharedVolumeTimeLeft(sampleRate: Int) {
        // An hour of 18 channels for one Copy at this rate; the Drive reads the same volume's free space.
        let oneCopyHour = Int64(18 * sampleRate * 3) * 3_600
        func texts(shares: Bool, recordTo: RecordTo = .both, driveAllowed: Bool = true, copies: TakeCopies = .none) -> [String] {
            StatusChip.make(
                usbChannelCount: 18, deviceAvailableBytes: oneCopyHour, drive: drive(bytes: oneCopyHour), mixer: nil,
                copies: copies, sampleRate: sampleRate, recordTo: recordTo, driveAllowed: driveAllowed, driveSharesDeviceVolume: shares
            ).map(\.text)
        }
        #expect(texts(shares: true) == ["Device 30 min", "Drive 30 min"])
        // An external drive, or the rule off: as before.
        #expect(texts(shares: false) == ["Device 1 h 00 min", "Drive 1 h 00 min"])
        // Only one Copy is written: This iPhone chosen, Free, or Drive only.
        #expect(texts(shares: true, recordTo: .device) == ["Device 1 h 00 min"])
        #expect(texts(shares: true, driveAllowed: false) == ["Device 1 h 00 min", "Drive · Pro"])
        #expect(texts(shares: true, recordTo: .drive) == ["Drive 1 h 00 min"])
        // During a Take, from its Copies: both writing, or the Drive retired.
        let both = TakeCopies(isRunning: true) { _ in .recording }
        #expect(texts(shares: true, copies: both) == ["Device 30 min", "Drive 30 min"])
        let driveFull = TakeCopies(isRunning: true) { $0 == .drive ? .full : .recording }
        #expect(texts(shares: true, copies: driveFull) == ["Device 1 h 00 min", "Drive full"])
    }

    @Test("The Device chip shows time left")
    func deviceTimeLeft() {
        let device = chips()[.device]

        #expect(device?.text == "Device 1 h 00 min")
        #expect(device?.state == .ok)
    }

    @Test("Under ten minutes left needs attention")
    func lowTimeLeftNeedsAttention() {
        let device = chips(deviceBytes: StatusChipsTests.anHour / 12)[.device]

        #expect(device?.text == "Device 5 min")
        #expect(device?.state == .attention)
    }

    @Test("Drive chip: not chosen, available and missing")
    func driveStates() {
        #expect(chips(drive: .notChosen)[.drive]?.text == "Drive not set")
        #expect(chips(drive: .notChosen)[.drive]?.state == .neutral)

        let available = chips(drive: drive(bytes: StatusChipsTests.anHour * 2))[.drive]
        #expect(available?.text == "Drive 2 h 00 min")
        #expect(available?.state == .ok)

        let missing = chips(drive: .unavailable(.notConnected(name: "SSD")))[.drive]
        #expect(missing?.text == "Drive missing")
        #expect(missing?.state == .attention)
    }

    @Test("A Copy that stopped during the Take is a failure on its chip")
    func interruptedCopyFails() {
        let result = chips(drive: drive(bytes: StatusChipsTests.anHour), copies: takeCopies(device: .recording, drive: .interrupted))

        #expect(result[.drive]?.text == "Drive stopped")
        #expect(result[.drive]?.state == .failed)
        #expect(result[.device]?.state == .ok)
    }

    @Test("Drive only: the Device chip shows time left while the Device stands by or stands in (#196)")
    func driveOnlyDeviceChip() {
        for device in [CopyState.standingBy, .standingIn] {
            let chip = StatusChip.make(
                usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour), mixer: nil,
                copies: takeCopies(device: device, drive: .recording)
            ).first { $0.kind == .device }

            #expect(chip?.text == "Device 1 h 00 min")
            #expect(chip?.state == .ok)
        }
    }

    @Test("Mixer chip: not linked, connecting, linked and down")
    func mixerStates() {
        #expect(chips(mixer: .notLinked)[.mixer]?.text == "Mixer not linked")
        #expect(chips(mixer: .notLinked)[.mixer]?.state == .neutral)
        #expect(chips(mixer: .connecting(host: "10.0.0.9"))[.mixer]?.text == "Mixer connecting")

        // The Mixer's own network name, so two XR18s on one network can be told apart (#328); the model and path
        // go to VoiceOver and stay as the text when the Mixer has no name.
        let up = chips(mixer: .linked(MixerIdentity(networkName: "FOH", model: "XR18", firmware: "1.0"), path: Self.wifiPath))[.mixer]
        #expect(up?.text == "FOH")
        #expect(up?.detail == "XR18 · Wi-Fi")
        #expect(up?.state == .ok)
        let unnamed = chips(mixer: .linked(Self.unnamedXR18, path: Self.wifiPath))[.mixer]
        #expect(unnamed?.text == "XR18 · Wi-Fi")
        #expect(unnamed?.detail == nil)

        let down = chips(mixer: .down(.noReply(host: "10.0.0.9")))[.mixer]
        #expect(down?.text == "Mixer down")
        #expect(down?.state == .attention)
    }

    static let unnamedXR18 = MixerIdentity(networkName: "  ", model: "XR18", firmware: "1.0")
    static let wifiPath = MixerLinkPath(interface: NetworkInterface(name: "en0", kind: .wifi, address: "192.168.1.23", netmask: "255.255.255.0", label: "Wi-Fi"))

    /// The text of an unnamed XR18's chip when its Link is held to `path`.
    func unnamedText(_ path: MixerLinkPath) -> String? {
        chips(mixer: .linked(Self.unnamedXR18, path: path))[.mixer]?.text
    }

    @Test("Mixer chip: the model and the network the Link is held to, or the model alone when it names none (ShowKit #104)")
    func mixerChipNetwork() {
        let usb = NetworkInterface(name: "en5", kind: .wiredEthernet, address: "10.0.0.2", netmask: "255.255.255.0", label: "USB Ethernet")
        let ethernet = NetworkInterface(name: "en0", kind: .wiredEthernet, address: "10.0.0.3", netmask: "255.255.255.0", label: "Ethernet")
        let other = NetworkInterface(name: "bridge0", kind: .other, address: "10.0.0.4", netmask: "255.255.255.0", label: "Other network")

        #expect(unnamedText(MixerLinkPath(interface: usb)) == "XR18 · USB Ethernet", "iPhone or iPad over a USB Ethernet adapter")
        #expect(unnamedText(MixerLinkPath(interface: ethernet)) == "XR18 · Ethernet", "a Mac's built-in Ethernet")
        #expect(unnamedText(Self.wifiPath) == "XR18 · Wi-Fi")
        #expect(unnamedText(.unbound) == "XR18", "held to no network: no trailing dot")
        #expect(unnamedText(MixerLinkPath(interface: other)) == "XR18", "an Other network is never named")

        // A named Mixer keeps its name as the text; the detail drops the network the same way.
        let named = chips(mixer: .linked(MixerIdentity(networkName: "FOH", model: "XR18", firmware: "1.0"), path: .unbound))[.mixer]
        #expect(named?.text == "FOH")
        #expect(named?.detail == "XR18")
    }

    @Test("Short text drops the word the icon already says, but keeps problems in full")
    func shortText() {
        let ok = chips(drive: drive(bytes: StatusChipsTests.anHour * 2))
        #expect(ok[.device]?.shortText == "1 h 00 min")
        #expect(ok[.drive]?.shortText == "2 h 00 min")
        #expect(ok[.mixer]?.shortText == "Mixer not linked")

        #expect(chips(drive: .notChosen)[.drive]?.shortText == "Drive not set")
        #expect(chips(drive: .unavailable(.notConnected(name: "SSD")))[.drive]?.shortText == "Drive missing")
        let stopped = chips(drive: drive(bytes: StatusChipsTests.anHour), copies: takeCopies(device: .recording, drive: .interrupted))
        #expect(stopped[.drive]?.shortText == "Drive stopped")
    }

    @Test("A Copy stopped for low space says it is full, not that it stopped (#560)")
    func fullChips() {
        let driveFull = chips(drive: drive(bytes: StatusChipsTests.anHour), copies: takeCopies(device: .recording, drive: .full))
        #expect(driveFull[.drive]?.text == "Drive full")
        #expect(driveFull[.drive]?.shortText == "Drive full")
        #expect(driveFull[.drive]?.state == .failed)
        #expect(driveFull[.device]?.text.hasPrefix("Device ") == true && driveFull[.device]?.text != "Device stopped")
        let deviceFull = chips(drive: drive(bytes: StatusChipsTests.anHour), copies: takeCopies(device: .full, drive: .recording))
        #expect(deviceFull[.device]?.text == "Device full")
        #expect(deviceFull[.device]?.state == .failed)
    }

    @Test("After a Take, a Copy that stopped during it no longer shows as stopped: the chips are back to time left")
    func stoppedOnlyWhileRunning() {
        let ended = TakeCopies(isRunning: false) { _ in .interrupted }
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour),
                                    mixer: nil, copies: ended).map(\.text)
        #expect(shown == ["Device 1 h 00 min", "Drive 1 h 00 min"])
    }

    @Test("Drive only between Takes, the Drive there: one chip, the Drive's, beside the Mixer's (#550)")
    func driveOnlyBetweenTakesDrive() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: .notLinked, copies: .none, recordTo: .drive).map(\.text)
        #expect(shown == ["Drive 2 h 00 min", "Mixer not linked"])
    }

    @Test("Drive only between Takes, no Drive: one chip, the Device's, since the Device would stand in (#550)")
    func driveOnlyBetweenTakesNoDrive() {
        for drive in [DriveStatus.notChosen, .unavailable(.notConnected(name: "SSD"))] {
            let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive,
                                        mixer: nil, copies: .none, recordTo: .drive).map(\.text)
            #expect(shown == ["Device 1 h 00 min"])
        }
    }

    @Test("A Drive-only Take with the Device standing by: one chip, the Drive's (#550)")
    func driveOnlyTakeStandingBy() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: nil, copies: takeCopies(driveOnly: true, device: .standingBy, drive: .recording))
        #expect(shown.map(\.text) == ["Drive 2 h 00 min"])
    }

    @Test("A Drive-only Take with the Device standing in for the Drive: one chip, the Device's (#550)")
    func driveOnlyTakeStandingIn() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: nil, copies: takeCopies(driveOnly: true, device: .standingIn, drive: .interrupted))
        #expect(shown.map(\.text) == ["Device 1 h 00 min"])
    }

    @Test("A Drive-only Take that started with no Drive: the Device records it, so one chip, the Device's (#550)")
    func driveOnlyTakeWithoutDrive() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour,
                                    drive: .unavailable(.notConnected(name: "SSD")), mixer: nil,
                                    copies: takeCopies(driveOnly: true, device: .recording, drive: .missing))
        #expect(shown.map(\.text) == ["Device 1 h 00 min"])
    }

    @Test("A Drive that joins a Drive-only Take takes the audio: one chip, the Drive's (#550)")
    func driveOnlyTakeDriveJoined() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: nil, copies: takeCopies(driveOnly: true, device: .recording, drive: .recording))
        #expect(shown.map(\.text) == ["Drive 2 h 00 min"])
    }

    @Test("The Device standing in for a stalled Drive that still reads recording: one chip, the Device's (#550)")
    func driveOnlyTakeStandingInStall() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: nil, copies: takeCopies(driveOnly: true, device: .standingIn, drive: .recording))
        #expect(shown.map(\.text) == ["Device 1 h 00 min"])
    }

    @Test("A stand-in that failed, with the Drive stopped too: one chip, the Drive's, saying it stopped (#550)")
    func driveOnlyTakeStandInFailed() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: nil, copies: takeCopies(driveOnly: true, device: .interrupted, drive: .interrupted))
        #expect(shown.map(\.text) == ["Drive stopped"])
        #expect(shown.first?.state == .failed)
    }

    @Test("A Drive-only Take with a Mixer: one of the Device and Drive chips, then the Mixer's (#550)")
    func driveOnlyTakeWithMixer() {
        let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                    mixer: .notLinked, copies: takeCopies(driveOnly: true, device: .standingBy, drive: .recording))
        #expect(shown.map(\.text) == ["Drive 2 h 00 min", "Mixer not linked"])
    }

    @Test("With the Device chosen on Pro, one chip, the Device's, whether the Drive is there, missing or not set (#805)")
    func deviceChosenBetweenTakes() {
        for drive in [drive(bytes: Self.anHour * 2), .notChosen, .unavailable(.notConnected(name: "SSD"))] {
            let shown = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive,
                                        mixer: .notLinked, copies: .none, recordTo: .device).map(\.text)
            #expect(shown == ["Device 1 h 00 min", "Mixer not linked"])
        }
    }

    @Test("A Take recorded to the Device shows the Device chip alone; a Take with a Drive Copy keeps both, whatever the setting (#805)")
    func deviceChosenDuringTake() {
        let missing = DriveStatus.unavailable(.notConnected(name: "SSD"))
        let deviceTake = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: missing, mixer: nil,
                                         copies: takeCopies(deviceOnly: true, device: .recording, drive: .missing))
        #expect(deviceTake.map(\.text) == ["Device 1 h 00 min"])
        let bothTake = StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive(bytes: Self.anHour * 2),
                                       mixer: nil, copies: takeCopies(device: .recording, drive: .interrupted), recordTo: .device)
        #expect(bothTake.map(\.text) == ["Device 1 h 00 min", "Drive stopped"])
    }

    @Test("A Link up on another Mixer than the Ready one asks for attention and names that Mixer (#647)")
    func otherMixerLinked() {
        func mixerChip(_ identity: MixerIdentity) -> StatusChip? {
            StatusChip.make(usbChannelCount: 32, deviceAvailableBytes: Self.anHour, drive: .notChosen,
                            mixer: .otherMixer(identity), copies: .none).last
        }
        let foh = MixerIdentity(networkName: "FOH", model: "XR18", firmware: "1.26")
        #expect(mixerChip(foh) == StatusChip(kind: .mixer, text: "Other Mixer linked", state: .attention, detail: "FOH · XR18"))
        let unnamed = MixerIdentity(networkName: "", model: "XR18", firmware: "1.26")
        #expect(mixerChip(unnamed) == StatusChip(kind: .mixer, text: "Other Mixer linked", state: .attention, detail: "XR18"))
        let blank = MixerIdentity(networkName: " ", model: "XR18", firmware: "1.26")
        #expect(mixerChip(blank)?.detail == "XR18", "a name of only spaces is no name")
        #expect(blank.nameAndModel == "XR18")
    }

    @Test("On Free a connected Drive says it's Pro, not a time left, and Drive only reads the same: the Take goes to the Device (#705)")
    func driveOnFree() {
        func make(_ drive: DriveStatus, recordTo: RecordTo = .both) -> [StatusChip] {
            StatusChip.make(usbChannelCount: 18, deviceAvailableBytes: Self.anHour, drive: drive, mixer: nil, copies: .none,
                            recordTo: recordTo, driveAllowed: false)
        }
        let free = make(drive(bytes: Self.anHour))
        #expect(free.map(\.kind) == [.device, .drive])
        #expect(free[1].text == "Drive · Pro")
        #expect(free[1].state == .neutral)
        #expect(make(drive(bytes: Self.anHour), recordTo: .drive) == free)
        #expect(make(drive(bytes: Self.anHour), recordTo: .device) == free, "the Device chosen on Free reads as before (#805)")
        #expect(make(.notChosen, recordTo: .device)[1].text == "Drive not set")
        #expect(make(.notChosen)[1].text == "Drive not set", "a Drive that isn't there reads as before")
    }
}
