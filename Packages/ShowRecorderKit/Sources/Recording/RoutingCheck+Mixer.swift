import MixerLink

/// The routing check's ties to the Mixer Link (#1400): names, the model, and the recording guide. Apart from
/// RoutingCheck.swift, whose judges need only ShowKit's `USBSendRouting` and so also build on Linux.
extension RoutingCheck {
    /// USB Channel to the name the Mixer gives what it carries, only where the Mixer named it: a channel with no name
    /// would read "Ch 1 USB 01".
    public static func names(from sources: [Source]) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: sources.enumerated().filter(\.element.hasMixerName).map { ($0.offset + 1, $0.element.name) })
    }

    /// The local inputs of the linked Mixer, from the model it names itself; nil unless it is a known X32 or M32.
    public static func localInputs(of state: MixerLinkState?) -> Int? {
        guard case .linked(let identity, _)? = state else { return nil }
        return x32LocalInputs(model: identity.model)
    }

    /// The slug of the family's recording guide on showrecorder.app; nil for anything else (the guides page).
    public static func guideSlug(for family: MixerFamily?) -> String? {
        switch family {
        case .xAir: "xr18"
        case .x32: "x32"
        case .wing: "wing"
        case nil: nil
        }
    }
}
