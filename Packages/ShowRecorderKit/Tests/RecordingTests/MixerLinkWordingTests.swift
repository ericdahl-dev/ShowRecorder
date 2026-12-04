import MixerLink
@testable import Recording
import Testing

/// ShowRecorder's words for each Mixer Link problem (ShowKit#41). ShowKit says only what happened; these are the
/// sentences ShowRecorder showed before ShowKit 0.6.0, pinned so the move changed none of them.
@Suite("Mixer Link wording")
struct MixerLinkWordingTests {
    static let step = GainStep(channel: 7, headamp: 7, fromGainDb: -6, toGainDb: 4, held: [:], limitedBy: nil, restore: ["gain/7": -6])

    static let table: [(MixerLinkProblem, String)] = [
        (.noReply(host: "10.0.0.9"),
         "No Mixer answered at 10.0.0.9. Check the IP address, and that you're on the same network as the Mixer."),
        (.networkUnreachable,
         "You're not on a network that can reach the Mixer. Join the Mixer's Wi-Fi network."),
        (.localNetworkDenied,
         "ShowRecorder isn't allowed to use the local network. Turn on Local Network for ShowRecorder in Settings › Privacy & Security."),
        (.invalidAddress("10.0.0"),
         "\"10.0.0\" isn't a valid Mixer address. Enter its IP address, such as 192.168.1.20, or its name, such as xr18.local."),
        (.hostNotFound("xr18.local"),
         "No Mixer named xr18.local was found on this network. Check the name, or enter the Mixer's IP address."),
        (.gainMoveInterrupted(step),
         "The Mixer stopped answering partway through moving channel 7's gain. Undo puts back what was changed."),
        (.gainMovedSinceStep,
         "The preamp's gain was changed after auto-gain moved it (by clip protection or on the Mixer), so it was left as it is. Undo puts the earlier gain back, and that undoes the change made since."),
        (.noPreamp(channel: 17),
         "Channel 17 on the Mixer has no preamp (its input is digital), so its gain can't be set."),
        (.fedFromUSB(channel: 3),
         "Channel 3 is fed from USB on the Mixer, so its preamp can't change what's recorded."),
        (.cantConnect(host: "192.168.1.146", port: 10024, code: 22),
         "ShowRecorder couldn't open a connection to the Mixer at 192.168.1.146:10024 (error 22). Check the address in Settings › Mixer Link and try Connect again."),
        (.other("timed out"),
         "The mixer connection failed: timed out"),
    ]

    /// Which case a problem is. An exhaustive switch: a case added in ShowKit stops this compiling until the table
    /// above has its sentence.
    static func caseName(_ problem: MixerLinkProblem) -> String {
        switch problem {
        case .noReply: "noReply"
        case .networkUnreachable: "networkUnreachable"
        case .localNetworkDenied: "localNetworkDenied"
        case .invalidAddress: "invalidAddress"
        case .hostNotFound: "hostNotFound"
        case .noPreamp: "noPreamp"
        case .fedFromUSB: "fedFromUSB"
        case .gainMoveInterrupted: "gainMoveInterrupted"
        case .gainMovedSinceStep: "gainMovedSinceStep"
        case .cantConnect: "cantConnect"
        case .other: "other"
        }
    }

    @Test("Every problem reads exactly as ShowRecorder said it before ShowKit 0.6.0")
    func everyCaseIsPinned() {
        for (problem, text) in Self.table {
            #expect(MixerLinkWording.text(for: problem) == text, "\(Self.caseName(problem))")
        }
    }

    @Test("The table has one row for each case")
    func tableCoversEveryCase() {
        let names = Self.table.map { Self.caseName($0.0) }
        #expect(Set(names).count == 11)
        #expect(names.count == 11)
    }

    @Test("Settings › Mixer Link shows the same words when the Link is down")
    func settingsTextUsesTheWording() {
        let status = MixerLinkStatus.down(.noReply(host: "10.0.0.9"))
        #expect(status.settingsText(describing: MixerLinkWording.text(for:))
            == "No Mixer answered at 10.0.0.9. Check the IP address, and that you're on the same network as the Mixer.")
    }
}
