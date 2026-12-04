import MixerLink

/// ShowRecorder's words for why the Mixer Link is down (ShowKit#41). ShowKit's `MixerLinkProblem` says only what
/// happened, so it names no app; each app words it. These are the sentences ShowRecorder showed before ShowKit 0.6.0.
public enum MixerLinkWording {
    public static func text(for problem: MixerLinkProblem) -> String {
        switch problem {
        case .noReply(let host):
            "No Mixer answered at \(host). Check the IP address, and that you're on the same network as the Mixer."
        case .networkUnreachable:
            "You're not on a network that can reach the Mixer. Join the Mixer's Wi-Fi network."
        case .localNetworkDenied:
            "ShowRecorder isn't allowed to use the local network. Turn on Local Network for ShowRecorder in Settings › Privacy & Security."
        case .invalidAddress(let text):
            "\"\(text)\" isn't a valid Mixer address. Enter its IP address, such as 192.168.1.20, or its name, such as xr18.local."
        case .hostNotFound(let host):
            "No Mixer named \(host) was found on this network. Check the name, or enter the Mixer's IP address."
        case .gainMoveInterrupted(let step):
            "The Mixer stopped answering partway through moving channel \(step.channel)'s gain. Undo puts back what was changed."
        case .gainMovedSinceStep:
            "The preamp's gain was changed after auto-gain moved it (by clip protection or on the Mixer), so it was left as it is. Undo puts the earlier gain back, and that undoes the change made since."
        case .noPreamp(let channel):
            "Channel \(channel) on the Mixer has no preamp (its input is digital), so its gain can't be set."
        case .fedFromUSB(let channel):
            "Channel \(channel) is fed from USB on the Mixer, so its preamp can't change what's recorded."
        case .cantConnect(let host, let port, let code):
            "ShowRecorder couldn't open a connection to the Mixer at \(host):\(port) (error \(code)). Check the address in Settings › Mixer Link and try Connect again."
        case .other(let description):
            "The mixer connection failed: \(description)"
        }
    }
}
