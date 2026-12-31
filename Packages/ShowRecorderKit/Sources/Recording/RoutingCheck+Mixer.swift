import MixerLink

/// The routing check's ties to the Mixer Link (#1400): names, the model, and the recording guide. Apart from
/// RoutingCheck.swift, whose judges need only ShowKit's `USBSendRouting`.
extension RoutingCheck {
    /// USB Channel to the name the Mixer gives what it carries (as shown, `displayName`, #1386), only where the Mixer named it: a channel with no name
    /// would read "Ch 1 USB 01".
    public static func names(from sources: [Source]) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: sources.enumerated().filter(\.element.hasMixerName).map { ($0.offset + 1, $0.element.displayName) })
    }

    /// The local inputs of the linked Mixer, from the model it names itself; nil unless it is a known X32 or M32.
    public static func localInputs(of state: MixerLinkState?) -> Int? {
        model(of: state).flatMap(x32LocalInputs(model:))
    }

    /// The reading when there is no routing control (`usbRoutingControl` nil): the Mixer Link's USB check still
    /// deciding, or several Mixers of the linked one's kind and none picked (#1018), are their own cases, because the
    /// routing can be read once the Mixer is picked. With the Link down or connecting, the Mixer can't be reached. Anything
    /// else is a Mixer ShowRecorder can't read.
    public static func readingWithoutControl(usbMixerUnsure: USBMixerCheck?, state: MixerLinkState?) -> Reading {
        switch usbMixerUnsure {
        case .checking: .checkingOtherMixers
        case .several(let found): .mixerUnsure(count: found.count)
        case .onlyOne, nil:
            switch state {
            case .down, .connecting: .unreadable(cantBeReached)
            case .linked, .otherMixer, .notLinked, nil: .notOffered
            }
        }
    }

    /// Said wherever the Mixer Link is down: here, and by a set up or an Undo.
    public static let cantBeReached = "The Mixer can't be reached right now."

    /// The model the linked Mixer names itself ("XR18", "M32R"); nil unless linked.
    public static func model(of state: MixerLinkState?) -> String? {
        guard case .linked(let identity, _)? = state else { return nil }
        return identity.model
    }

    /// The slug of the family's recording guide on showrecorder.app (an M32 has its own); nil for anything else (the
    /// guides page).
    public static func guideSlug(for family: MixerFamily?, model: String? = nil) -> String? {
        switch family {
        case .xAir: "xr18"
        case .x32: model?.uppercased().hasPrefix("M32") == true ? "m32" : "x32"
        case .wing: "wing"
        case nil: nil
        }
    }
}
